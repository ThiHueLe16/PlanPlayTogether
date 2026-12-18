import Foundation
import Observation

/// A plan's chat: the history in pages, live messages over the socket, sending (socket first, REST when the echo
/// doesn't come), photos, who is typing, and my read marker.
@MainActor
@Observable
final class ChatViewModel {
    static let pageSize = 50
    /// "I'm typing" is sent at most this often (the server drops more anyway).
    static let typingInterval: TimeInterval = 3
    /// Worth trying again by their code: refusals on the socket carry no HTTP status.
    static let retryableCodes: Set<APIErrorCode?> = [.rateLimited, .internalError, .requestInProgress, .mediaNotReady]

    let context: PlanContext
    private(set) var state: AsyncState<ChatTimeline> = .idle
    /// My messages the server hasn't confirmed yet, in the order I sent them.
    private(set) var outgoing: [OutgoingMessage] = []
    /// My user id, once known: my messages are shown on the right.
    private(set) var myId: String?
    private(set) var isLoadingOlder = false
    /// Why older messages didn't load (shown in place of "Load earlier").
    private(set) var olderProblem: String?
    /// A failed refresh while the chat is shown: it stays, this says why it didn't update.
    private(set) var refreshProblem: String?
    /// The socket's state, for a "Connecting…" hint.
    private(set) var connection: RealtimeConnectionState = .idle
    /// Who is typing right now (not me), sorted.
    private(set) var typingNames: [String] = []
    /// The plan is deleted or I'm no longer a member: nothing can be sent.
    private(set) var isUnavailable = false
    var draft = "" {
        didSet {
            if draft.count > oldValue.count { signalTyping() }
        }
    }

    @ObservationIgnored private let services: ChatServices
    /// Every picked photo: a file still there when the chat goes away (even without `leave()`) is deleted.
    @ObservationIgnored private let photoFiles = TemporaryFiles()
    @ObservationIgnored private let echoTimeout: Duration
    @ObservationIgnored private let now: @Sendable () -> Date
    /// Bumped by every load: an older answer that arrives later is dropped.
    @ObservationIgnored private var generation = 0
    /// Sends waiting for their echo on the socket; resumed with `true` once it came or the server refused it.
    /// The token ties a timeout to its own wait, so an old timer never ends a retry's wait.
    @ObservationIgnored private var echoWaiters: [String: (token: UUID, continuation: CheckedContinuation<Bool, Never>)] = [:]
    /// One read-marker request at a time; the newest message wins.
    @ObservationIgnored private let readMarker = CoalescedRefresh()
    /// One reload after reconnects at a time.
    @ObservationIgnored private let reloader = CoalescedRefresh()
    @ObservationIgnored private var lastReadSent: String?
    @ObservationIgnored private var typingSentAt: Date?
    @ObservationIgnored private var typing = TypingTracker()

    /// - Parameter echoTimeout: how long a message sent over the socket may take to come back before it is sent
    ///   again over REST (the same `clientMsgId`, so never twice).
    init(
        context: PlanContext,
        services: ChatServices,
        echoTimeout: Duration = .seconds(5),
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.context = context
        self.services = services
        self.echoTimeout = echoTimeout
        self.now = now
    }

    // MARK: Showing

    var rows: [ChatRow] {
        ChatRow.rows(messages: state.value?.messages ?? [], outgoing: outgoing, myId: myId)
    }

    var canSend: Bool { !isUnavailable && ChatDraft.canSend(draft) }

    var remainingCharacters: Int? { ChatDraft.remaining(draft) }

    /// "Ben is typing…", "Ben and Maya are typing…".
    var typingText: String? {
        switch typingNames.count {
        case 0: nil
        case 1: String(localized: "\(typingNames[0]) is typing…")
        case 2, 3: String(localized: "\(typingNames.formatted(.list(type: .and))) are typing…")
        default: String(localized: "Several people are typing…")
        }
    }

    // MARK: Loading

    /// The newest page; merged into what is shown when the chat is already loaded (after a reconnect).
    func load() async {
        async let newestDone: Void = loadNewest()
        async let meDone: Void = loadMe()
        _ = await (newestDone, meDone)
        await readMarker.run { await self.markRead() }
    }

    func loadOlder() async {
        guard !isLoadingOlder, let cursor = state.value?.olderCursor else { return }
        isLoadingOlder = true
        olderProblem = nil
        defer { isLoadingOlder = false }
        do {
            let page = try await services.repository.messages(
                planId: context.planId, page: PageRequest(cursor: cursor, limit: Self.pageSize))
            // Replaced by a newer page meanwhile (a reconnect after a long gap): this one no longer fits.
            guard var timeline = state.value, timeline.olderCursor == cursor else { return }
            timeline.appendOlder(page)
            state = .loaded(timeline)
        } catch {
            olderProblem = ErrorPresentation(error)?.message
        }
    }

    /// Follows the socket while the screen is shown: messages, typing, refused sends and the connection state.
    /// Returns when the calling task is cancelled.
    func run() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.followMessages() }
            group.addTask { await self.followActivity() }
            group.addTask { await self.followErrors() }
            group.addTask { await self.followConnection() }
        }
    }

    // MARK: Sending

    func send() async {
        guard canSend else { return }
        let message = OutgoingMessage(content: .text(ChatDraft.normalized(draft)))
        draft = ""
        outgoing.append(message)
        await deliver(message.clientMsgId)
    }

    /// Sends picked photos in the order picked, one message each (our temporary copies, deleted once sent or
    /// discarded).
    func sendImages(_ files: [URL]) async {
        guard !isUnavailable else {
            for file in files { try? FileManager.default.removeItem(at: file) }
            return
        }
        photoFiles.adopt(files)
        let messages = files.map { OutgoingMessage(content: .image(file: $0, mediaId: nil)) }
        outgoing.append(contentsOf: messages)
        for message in messages {
            await deliver(message.clientMsgId)
        }
    }

    func retry(_ clientMsgId: String) async {
        guard !isUnavailable, let index = outgoingIndex(clientMsgId), outgoing[index].isFailed else { return }
        outgoing[index].status = .sending
        await deliver(clientMsgId)
    }

    /// The screen closes: messages that failed to send are dropped with their photo files (those still sending
    /// finish on their own).
    func leave() {
        for message in outgoing where message.isFailed {
            message.file.map { try? FileManager.default.removeItem(at: $0) }
        }
        outgoing.removeAll { $0.isFailed }
    }

    /// Removes a message that failed to send.
    func discard(_ clientMsgId: String) {
        guard let index = outgoingIndex(clientMsgId), outgoing[index].isFailed else { return }
        let removed = outgoing.remove(at: index)
        removed.file.map { try? FileManager.default.removeItem(at: $0) }
    }

    // MARK: Private — loading

    private func loadNewest() async {
        generation += 1
        let started = generation
        if state.value == nil { state = .loading }
        // What was shown before asking: live messages that arrive meanwhile must not hide a gap.
        let anchor = state.value?.newest?.id
        do {
            let page = try await services.repository.messages(
                planId: context.planId, page: PageRequest(limit: Self.pageSize))
            guard started == generation else { return }
            refreshProblem = nil
            if var timeline = state.value {
                timeline.merge(newest: page, anchorId: anchor)
                state = .loaded(timeline)
            } else {
                state = .loaded(ChatTimeline(newest: page))
            }
            confirmDelivered()
        } catch {
            guard started == generation else { return }
            if [.notPlanMember, .planNotFound, .planPurged].contains(error.code) {
                markUnavailable()
                return
            }
            guard let presentation = ErrorPresentation(error) else { return }
            if state.value == nil {
                state = .failed(presentation)
            } else {
                refreshProblem = presentation.message
            }
        }
    }

    /// Asked again on every load until it is known.
    private func loadMe() async {
        guard myId == nil else { return }
        myId = try? await services.currentUser.userId()
    }

    /// Moves my read marker to the newest message shown; a failure is tried again with the next message.
    private func markRead() async {
        guard !isUnavailable, let newest = state.value?.newest, newest.id != lastReadSent else { return }
        lastReadSent = newest.id
        do {
            try await services.repository.markRead(planId: context.planId, messageId: newest.id)
        } catch {
            if lastReadSent == newest.id { lastReadSent = nil }
        }
    }

    private func markUnavailable() {
        isUnavailable = true
        for message in outgoing {
            setFailed(message.clientMsgId, String(localized: "This plan was deleted, or you're no longer a member."),
                      canRetry: false)
        }
        if state.value == nil {
            state = .failed(ErrorPresentation(
                title: String(localized: "Plan not available"),
                message: String(localized: "This plan was deleted, or you're no longer a member."),
                canRetry: false))
        }
    }

    // MARK: Private — the socket

    private func followMessages() async {
        let stream = await services.realtime.subscribe(PlanTopics.messages(planId: context.planId))
        do {
            for try await event in stream {
                switch event {
                case .subscribed:
                    // Whatever was sent while not subscribed (also since the first load). Not awaited: live
                    // messages and echoes keep being read meanwhile.
                    if state.value != nil {
                        Task { await reloader.run { await self.load() } }
                    }
                case .message(let data):
                    guard let message = try? JSONCoding.decoder().decode(ChatMessage.self, from: data) else { continue }
                    await received(message)
                }
            }
        } catch let error as RealtimeError {
            if case .refused(let server) = error, [.notPlanMember, .planNotFound, .forbidden].contains(server.code) {
                markUnavailable()
            }
        } catch {}
    }

    private func followActivity() async {
        let stream = await services.realtime.subscribe(PlanTopics.activity(planId: context.planId))
        do {
            for try await event in stream {
                guard case .message(let data) = event, let signal = PlanActivity.decode(data),
                      signal.type == .typing, let actor = signal.actor,
                      let myId, actor.id != myId else { continue }   // until I know who I am, my own devices could show
                typing.noteTyping(actor, at: now())
                updateTyping()
                scheduleTypingUpdate()
            }
        } catch {}
    }

    /// A message the server refused on the socket comes back here with its `clientMsgId`.
    private func followErrors() async {
        for await error in await services.realtime.userErrors() {
            guard let clientMsgId = error.details?["clientMsgId"]?.stringValue,
                  isSending(clientMsgId) else { continue }
            fail(clientMsgId, with: .server(error))
            settleEcho(clientMsgId, settled: true)
        }
    }

    private func followConnection() async {
        for await state in await services.realtime.stateUpdates() {
            connection = state
        }
    }

    private func received(_ message: ChatMessage) async {
        if let clientMsgId = message.clientMsgId {
            confirm(clientMsgId)
        }
        if let sender = message.sender {
            typing.stopped(sender.id)
            updateTyping()
        }
        guard var timeline = state.value else { return }
        let isNew = timeline.insert(message)
        state = .loaded(timeline)
        // Not awaited: the next message is read at once, and the request outlives the screen.
        if isNew { Task { await readMarker.run { await self.markRead() } } }
    }

    // MARK: Private — sending

    private func deliver(_ clientMsgId: String) async {
        guard await uploadIfNeeded(clientMsgId), let body = pendingMessage(clientMsgId)?.body else { return }
        if await sendOverSocket(body) { return }
        guard isSending(clientMsgId) else { return }
        do {
            let message = try await services.repository.send(planId: context.planId, body)
            await received(message)
        } catch {
            guard isSending(clientMsgId) else { return }
            fail(clientMsgId, with: error)
        }
    }

    /// Uploads a picked photo that has no media id yet. `false` when it failed (the message shows why).
    private func uploadIfNeeded(_ clientMsgId: String) async -> Bool {
        guard let message = pendingMessage(clientMsgId) else { return false }
        guard case .image(let file, nil) = message.content else { return true }
        do {
            let media = try await services.uploader.upload(fileAt: file, as: .chatImage)
            guard let index = outgoingIndex(clientMsgId) else { return false }
            outgoing[index].content = .image(file: file, mediaId: media.mediaId)
            return true
        } catch {
            setFailed(clientMsgId, PhotoUploadProblem.message(for: error), canRetry: PhotoUploadProblem.canRetry(error))
            return false
        }
    }

    /// `true` when the socket settled the message: its echo came, or the server refused it. `false` when it
    /// couldn't be sent or no echo came in time: then REST sends it (the same `clientMsgId`).
    private func sendOverSocket(_ body: SendMessageBody) async -> Bool {
        do {
            try await services.realtime.send(body, to: PlanTopics.sendMessage(planId: context.planId))
        } catch {
            return false
        }
        guard isSending(body.clientMsgId) else { return true }
        return await waitForEcho(body.clientMsgId)
    }

    private func waitForEcho(_ clientMsgId: String) async -> Bool {
        let key = clientMsgId.lowercased()
        let timeout = echoTimeout
        let token = UUID()
        return await withCheckedContinuation { continuation in
            echoWaiters.removeValue(forKey: key)?.continuation.resume(returning: false)
            echoWaiters[key] = (token, continuation)
            Task { [weak self] in
                try? await Task.sleep(for: timeout)
                self?.settleEcho(key, settled: false, token: token)
            }
        }
    }

    /// Ends the wait for `clientMsgId`'s echo; with `token`, only if it is still that wait.
    private func settleEcho(_ clientMsgId: String, settled: Bool, token: UUID? = nil) {
        let key = clientMsgId.lowercased()
        guard let waiter = echoWaiters[key], token == nil || waiter.token == token else { return }
        echoWaiters[key] = nil
        waiter.continuation.resume(returning: settled)
    }

    /// The server has the message: it leaves the outgoing list (and its photo file is deleted).
    private func confirm(_ clientMsgId: String) {
        settleEcho(clientMsgId, settled: true)
        guard let index = outgoingIndex(clientMsgId) else { return }
        let confirmed = outgoing.remove(at: index)
        confirmed.file.map { try? FileManager.default.removeItem(at: $0) }
    }

    /// Outgoing messages a reload shows as sent (their echo was missed while offline).
    private func confirmDelivered() {
        guard let timeline = state.value else { return }
        for message in outgoing where timeline.contains(clientMsgId: message.clientMsgId) {
            confirm(message.clientMsgId)
        }
    }

    private func fail(_ clientMsgId: String, with error: APIError) {
        switch error.code {
        case .notPlanMember, .planNotFound, .planPurged:
            markUnavailable()
        case .validationFailed:
            let onBody = error.serverError?.fieldErrors.contains { $0.field == "body" } ?? false
            let message = onBody
                ? String(localized: "This message can't be sent: it contains characters that aren't allowed.")
                : (error.serverError?.message ?? String(localized: "The message wasn't sent."))
            setFailed(clientMsgId, message, canRetry: false)
        case .mediaNotFound:
            // The upload is gone (expired before sending): the next try uploads the photo again.
            if let index = outgoingIndex(clientMsgId), case .image(let file, _) = outgoing[index].content {
                outgoing[index].content = .image(file: file, mediaId: nil)
            }
            setFailed(clientMsgId, String(localized: "The photo wasn't sent."), canRetry: true)
        default:
            let message = ErrorPresentation(error)?.message ?? String(localized: "The message wasn't sent.")
            setFailed(clientMsgId, message, canRetry: error.isRetryable || Self.retryableCodes.contains(error.code))
        }
    }

    private func setFailed(_ clientMsgId: String, _ message: String, canRetry: Bool) {
        guard let index = outgoingIndex(clientMsgId) else { return }
        outgoing[index].status = .failed(message, canRetry: canRetry)
    }

    private func outgoingIndex(_ clientMsgId: String) -> Int? {
        let key = clientMsgId.lowercased()
        return outgoing.firstIndex { $0.clientMsgId == key }
    }

    private func pendingMessage(_ clientMsgId: String) -> OutgoingMessage? {
        outgoingIndex(clientMsgId).map { outgoing[$0] }
    }

    private func isSending(_ clientMsgId: String) -> Bool {
        pendingMessage(clientMsgId)?.status == .sending
    }

    // MARK: Private — typing

    private func signalTyping() {
        guard connection == .connected, !isUnavailable, !ChatDraft.normalized(draft).isEmpty else { return }
        let current = now()
        if let sent = typingSentAt, current.timeIntervalSince(sent) < Self.typingInterval { return }
        typingSentAt = current
        let realtime = services.realtime
        let destination = PlanTopics.typing(planId: context.planId)
        Task { try? await realtime.send(TypingBody(), to: destination) }
    }

    private func updateTyping() {
        let names = typing.names(at: now())
        if names != typingNames { typingNames = names }
    }

    /// Clears the indicator once a signal ran out, if no newer one came.
    private func scheduleTypingUpdate() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(TypingTracker.window))
            self?.updateTyping()
        }
    }
}
