import Foundation

/// STOMP over one WebSocket (contract §10), shared by every feature.
///
/// - Connects when the first subscription starts; closes `linger` after the last one ended.
/// - CONNECT carries the session's access token. `TOKEN_EXPIRED` (also sent unprompted shortly before expiry)
///   refreshes through `AuthSession` and reconnects; other drops reconnect with growing pauses.
/// - After every (re)connect each subscription is sent again and its stream yields `.subscribed`, so the feature
///   refetches over REST whatever arrived while it was offline. (Spring's broker sends no RECEIPT for SUBSCRIBE, so
///   `.subscribed` follows the written frame; the `receipt` header only lets an ERROR name the refused one.)
/// - A refused subscription ends only that stream, as does the server dropping a plan's subscriptions (leave,
///   removal, deletion: `NOT_PLAN_MEMBER` with `details.planId` on `/user/queue/errors`).
/// - Heart-beats both ways; a server silent for `missedHeartbeats` intervals counts as gone.
///
/// Every await is followed by a check that the run loop and connection are still the current ones, so a loop
/// that was stopped (suspend, sign-out) never touches a newer connection or a newer sign-in's subscriptions.
actor WebSocketClient: RealtimeClient {
    private struct Subscription {
        let destination: String
        let continuation: AsyncThrowingStream<RealtimeEvent, any Error>.Continuation
        /// SUBSCRIBE was sent on the current connection.
        var isActive = false
    }

    /// Why one connection ended, and what to do next.
    private enum Ending {
        case dropped
        case tokenExpired(AccessGrant)
        case unauthenticated(AccessGrant)
        case refused(subscriptionID: Int, APIServerError)
        case sessionEnded
        case sessionChanged
        case cancelled
    }

    static let userErrorsDestination = "/user/queue/errors"
    private static let userErrorsTag = "errors"

    private let url: URL
    private let session: AuthSession
    private let connector: any WebSocketConnector
    private let timing: RealtimeTiming
    private let onSessionEnded: @Sendable () async -> Void

    private var subscriptions: [Int: Subscription] = [:]
    private var nextSubscriptionID = 0
    private var connection: (any WebSocketConnection)?
    private var isConnected = false
    private var connectedSince: ContinuousClock.Instant?
    private var livenessLimit: Duration?
    private var lastReceived = ContinuousClock.now
    private var background: [Task<Void, Never>] = []
    private var runner: Task<Void, Never>?
    private var runID = 0
    private var linger: Task<Void, Never>?
    private var isSuspended = false
    /// The sign-in the current subscriptions belong to.
    private var pinnedGeneration: Int?
    private var stateObservers: [Int: AsyncStream<RealtimeConnectionState>.Continuation] = [:]
    private var errorObservers: [Int: AsyncStream<APIServerError>.Continuation] = [:]
    private var nextObserverID = 0

    private(set) var state: RealtimeConnectionState = .idle {
        didSet {
            guard state != oldValue else { return }
            for observer in stateObservers.values { observer.yield(state) }
        }
    }

    init(
        url: URL,
        session: AuthSession,
        connector: any WebSocketConnector = URLSessionWebSocketConnector(),
        timing: RealtimeTiming = .standard,
        onSessionEnded: @escaping @Sendable () async -> Void = {}
    ) {
        self.url = url
        self.session = session
        self.connector = connector
        self.timing = timing
        self.onSessionEnded = onSessionEnded
    }

    // MARK: RealtimeClient

    /// Destinations are lower-cased: the server broadcasts to lower-case plan UUIDs, while `UUID.uuidString` is
    /// upper-case, and the broker matches destinations exactly.
    func subscribe(_ destination: String) async -> AsyncThrowingStream<RealtimeEvent, any Error> {
        linger?.cancel()
        linger = nil
        let (stream, continuation) = AsyncThrowingStream<RealtimeEvent, any Error>.makeStream()
        let id = nextSubscriptionID
        nextSubscriptionID += 1
        subscriptions[id] = Subscription(destination: destination.lowercased(), continuation: continuation)
        continuation.onTermination = { [weak self] _ in
            Task { await self?.unsubscribe(id) }
        }
        if isSuspended {
            state = .suspended
        }
        ensureRunning()
        if isConnected, let connection {
            await sendSubscribe(id, on: connection)
        }
        return stream
    }

    func send<Body: Encodable & Sendable>(_ body: Body, to destination: String) async throws(RealtimeError) {
        guard isConnected, let connection else { throw .notConnected }
        let data: Data
        do {
            data = try JSONCoding.encoder().encode(body)
        } catch {
            throw .invalidPayload
        }
        let frame = StompFrame("SEND", headers: [
            StompHeader("destination", destination.lowercased()),
            StompHeader("content-type", "application/json"),
        ], body: data)
        do {
            try await connection.send(StompWireFormat.encode(frame))
        } catch {
            throw .notConnected
        }
    }

    func userErrors() -> AsyncStream<APIServerError> {
        let (stream, continuation) = AsyncStream<APIServerError>.makeStream()
        let id = nextObserverID
        nextObserverID += 1
        errorObservers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeErrorObserver(id) }
        }
        return stream
    }

    func stateUpdates() -> AsyncStream<RealtimeConnectionState> {
        let (stream, continuation) = AsyncStream<RealtimeConnectionState>.makeStream()
        let id = nextObserverID
        nextObserverID += 1
        stateObservers[id] = continuation
        continuation.yield(state)
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeStateObserver(id) }
        }
        return stream
    }

    // MARK: App lifecycle

    /// The app went to the background: close the socket, keep the subscriptions for `resume()`.
    func suspend() {
        isSuspended = true
        cancelLinger()
        stopRunner()
        state = subscriptions.isEmpty ? .idle : .suspended
    }

    /// Back in the foreground: reconnect if anything is subscribed (streams then yield `.subscribed` again).
    func resume() {
        isSuspended = false
        if subscriptions.isEmpty {
            state = .idle
        }
        ensureRunning()
    }

    /// Sign-out: ends every subscription stream and closes the socket.
    func stop() {
        cancelLinger()
        stopRunner()
        let ended = subscriptions.values
        subscriptions = [:]
        pinnedGeneration = nil
        for subscription in ended { subscription.continuation.finish() }
        state = .idle
    }

    // MARK: Run loop

    private func ensureRunning() {
        guard runner == nil, !subscriptions.isEmpty, !isSuspended else { return }
        runID += 1
        let id = runID
        runner = Task { await self.run(id) }
    }

    private func stopRunner() {
        runner?.cancel()
        runner = nil
        runID += 1
        closeConnection()
    }

    private func isCurrent(_ id: Int) -> Bool {
        id == runID && !Task.isCancelled
    }

    private func run(_ id: Int) async {
        var attempt = 0
        var tokenExpiries = 0
        while isCurrent(id), !subscriptions.isEmpty, !isSuspended {
            state = attempt == 0 && tokenExpiries == 0 ? .connecting : .reconnecting
            let ending = await connectOnce(id)
            // A stopped run's socket was closed by `stopRunner`; `connection` may already be a newer run's.
            guard isCurrent(id) else { return }
            let wasHealthy = connectedSince.map { ContinuousClock.now - $0 >= timing.healthyAfter } ?? false
            closeConnection()
            if wasHealthy {
                attempt = 0
                tokenExpiries = 0
            }

            switch ending {
            case .dropped:
                attempt += 1
                await pause(attempt)
            case .tokenExpired(let grant):
                tokenExpiries += 1
                if tokenExpiries > 1 {
                    // Expired again right after a refresh (clock skew, server trouble): don't rotate tokens in a loop.
                    await pause(tokenExpiries - 1)
                    guard isCurrent(id) else { return }
                }
                do {
                    let fresh = try await session.accessToken(replacing: grant)
                    guard isCurrent(id) else { return }
                    if fresh == nil {
                        await endAll(.sessionEnded)
                    }
                } catch .sessionEnded {
                    guard isCurrent(id) else { return }
                    await endAll(.sessionEnded)
                } catch .sessionChanged {
                    guard isCurrent(id) else { return }
                    await endAll(.sessionChanged)
                } catch {
                    guard isCurrent(id) else { return }
                    attempt += 1
                    await pause(attempt)
                }
            case .unauthenticated(let grant):
                let ended = await session.endSession(ifCurrent: grant)
                guard isCurrent(id) else { return }
                await endAll(ended ? .sessionEnded : .sessionChanged)
            case .refused(let subscriptionID, let error):
                if let refused = subscriptions.removeValue(forKey: subscriptionID) {
                    refused.continuation.finish(throwing: RealtimeError.refused(error))
                    // Not a member: the plan's other topic would be refused on the next connection too.
                    if error.code == .notPlanMember || error.code == .planNotFound,
                       let prefix = Self.planPrefix(of: refused.destination) {
                        endStreams(under: prefix, with: error)
                    }
                }
                attempt += 1
                await pause(attempt)
            case .sessionEnded:
                await endAll(.sessionEnded)
            case .sessionChanged:
                await endAll(.sessionChanged)
            case .cancelled:
                return
            }
        }
        guard isCurrent(id) else { return }
        runner = nil
        if subscriptions.isEmpty {
            state = .idle
        } else if isSuspended {
            state = .suspended
        }
    }

    private func pause(_ attempt: Int) async {
        try? await Task.sleep(for: timing.reconnectDelay(attempt: attempt))
    }

    /// Opens one connection and serves it until it ends.
    private func connectOnce(_ id: Int) async -> Ending {
        let grant: AccessGrant
        do {
            let current = try await session.accessToken()
            guard isCurrent(id) else { return .cancelled }
            guard let current else { return .sessionEnded }
            grant = current
        } catch .sessionEnded {
            return .sessionEnded
        } catch .sessionChanged {
            return .sessionChanged
        } catch {
            return .dropped
        }
        if let pinnedGeneration, pinnedGeneration != grant.generation {
            return .sessionChanged
        }
        pinnedGeneration = grant.generation

        let connection = connector.connect(to: url)
        self.connection = connection
        connectedSince = nil
        lastReceived = .now
        livenessLimit = timing.connectTimeout
        startWatchdog(for: connection)

        do {
            try await connection.send(StompWireFormat.encode(connectFrame(token: grant.token)))
            while true {
                let data = try await connection.receive()
                guard isCurrent(id), self.connection === connection else { return .cancelled }
                lastReceived = .now
                for frame in try StompWireFormat.decode(data) {
                    switch frame.command {
                    case "CONNECTED":
                        await didConnect(frame, on: connection)
                        guard isCurrent(id), self.connection === connection else { return .cancelled }
                    case "MESSAGE":
                        route(frame)
                    case "ERROR":
                        return ending(for: frame, grant: grant)
                    default:
                        continue
                    }
                }
            }
        } catch {
            return isCurrent(id) ? .dropped : .cancelled
        }
    }

    private func connectFrame(token: String) -> StompFrame {
        let heartbeat = timing.heartbeatMilliseconds
        return StompFrame("CONNECT", headers: [
            StompHeader("accept-version", "1.2"),
            StompHeader("host", url.host() ?? "localhost"),
            StompHeader("heart-beat", "\(heartbeat),\(heartbeat)"),
            StompHeader("Authorization", "Bearer \(token)"),
        ])
    }

    private func didConnect(_ frame: StompFrame, on connection: any WebSocketConnection) async {
        isConnected = true
        connectedSince = .now
        state = .connected
        let heartbeat = StompHeartbeat(offered: timing.heartbeatMilliseconds, serverHeader: frame[header: "heart-beat"])
        livenessLimit = heartbeat.incoming.map { $0 * timing.missedHeartbeats }
        if let outgoing = heartbeat.outgoing {
            startHeartbeats(every: outgoing, on: connection)
        }

        let errors = StompFrame("SUBSCRIBE", headers: [
            StompHeader("id", Self.userErrorsTag),
            StompHeader("destination", Self.userErrorsDestination),
        ])
        try? await connection.send(StompWireFormat.encode(errors))
        for id in subscriptions.keys.sorted() {
            guard self.connection === connection else { return }
            await sendSubscribe(id, on: connection)
        }
    }

    private func route(_ frame: StompFrame) {
        let tag = frame[header: "subscription"]
        if tag == Self.userErrorsTag {
            handleUserError(frame.body)
        } else if let id = Self.subscriptionID(tag) {
            subscriptions[id]?.continuation.yield(.message(frame.body))
        }
    }

    /// `/user/queue/errors`: shown to observers; `NOT_PLAN_MEMBER` with `planId` also ends that plan's streams
    /// (the server already dropped them).
    private func handleUserError(_ body: Data) {
        guard let error = ResponseReader().serverError(envelope: body, status: 0) else { return }
        for observer in errorObservers.values { observer.yield(error) }
        guard error.code == .notPlanMember, let planId = error.details?["planId"]?.stringValue else { return }
        endStreams(under: "/topic/plans/\(planId.lowercased())/", with: error)
        if subscriptions.isEmpty {
            scheduleLinger()
        }
    }

    private func endStreams(under prefix: String, with error: APIServerError) {
        for (id, subscription) in subscriptions where subscription.destination.hasPrefix(prefix) {
            subscriptions.removeValue(forKey: id)
            subscription.continuation.finish(throwing: RealtimeError.refused(error))
        }
    }

    /// `/topic/plans/<id>/` of a plan topic, else `nil`.
    private static func planPrefix(of destination: String) -> String? {
        let parts = destination.split(separator: "/", omittingEmptySubsequences: true)
        guard parts.count >= 3, parts[0] == "topic", parts[1] == "plans" else { return nil }
        return "/topic/plans/\(parts[2])/"
    }

    private func ending(for frame: StompFrame, grant: AccessGrant) -> Ending {
        let code = APIErrorCode(rawValue: frame[header: "message"] ?? "")
        let error = ResponseReader().serverError(envelope: frame.body, status: 0)
            ?? APIServerError(status: 0, code: code, message: "", details: nil, traceId: nil, retryAfterSeconds: nil)
        switch code {
        case .tokenExpired:
            return .tokenExpired(grant)
        case .unauthenticated:
            return .unauthenticated(grant)
        case .notPlanMember, .planNotFound, .forbidden:
            if let id = Self.subscriptionID(frame[header: "receipt-id"]), subscriptions[id] != nil {
                return .refused(subscriptionID: id, error)
            }
            return .dropped
        default:
            return .dropped
        }
    }

    // MARK: Subscriptions

    private func sendSubscribe(_ id: Int, on connection: any WebSocketConnection) async {
        guard self.connection === connection, isConnected,
              var subscription = subscriptions[id], !subscription.isActive else { return }
        subscription.isActive = true
        subscriptions[id] = subscription
        let tag = Self.tag(id)
        let frame = StompFrame("SUBSCRIBE", headers: [
            StompHeader("id", tag),
            StompHeader("destination", subscription.destination),
            StompHeader("receipt", tag),
        ])
        do {
            try await connection.send(StompWireFormat.encode(frame))
        } catch {
            return // the receive loop notices the dead socket and reconnects
        }
        guard self.connection === connection else { return }
        subscriptions[id]?.continuation.yield(.subscribed)
    }

    private func unsubscribe(_ id: Int) async {
        guard let subscription = subscriptions.removeValue(forKey: id) else { return }
        if subscriptions.isEmpty {
            scheduleLinger()
        }
        if subscription.isActive, isConnected, let connection {
            let frame = StompFrame("UNSUBSCRIBE", headers: [StompHeader("id", Self.tag(id))])
            try? await connection.send(StompWireFormat.encode(frame))
        }
    }

    private func scheduleLinger() {
        cancelLinger()
        let delay = timing.linger
        linger = Task {
            if delay > .zero {
                try? await Task.sleep(for: delay)
            }
            guard !Task.isCancelled else { return }
            self.lingerEnded()
        }
    }

    private func cancelLinger() {
        linger?.cancel()
        linger = nil
    }

    private func lingerEnded() {
        linger = nil
        guard subscriptions.isEmpty else { return }
        stopRunner()
        state = .idle
    }

    private func endAll(_ error: RealtimeError) async {
        let ended = subscriptions.values
        subscriptions = [:]
        pinnedGeneration = nil
        for subscription in ended { subscription.continuation.finish(throwing: error) }
        if error == .sessionEnded {
            await onSessionEnded()
        }
    }

    private func removeStateObserver(_ id: Int) {
        stateObservers[id] = nil
    }

    private func removeErrorObserver(_ id: Int) {
        errorObservers[id] = nil
    }

    private static func tag(_ id: Int) -> String { "sub-\(id)" }

    private static func subscriptionID(_ tag: String?) -> Int? {
        guard let tag, tag.hasPrefix("sub-") else { return nil }
        return Int(tag.dropFirst(4))
    }

    // MARK: Connection housekeeping

    private func closeConnection() {
        for task in background { task.cancel() }
        background = []
        connection?.close()
        connection = nil
        isConnected = false
        connectedSince = nil
        livenessLimit = nil
        for id in subscriptions.keys {
            subscriptions[id]?.isActive = false
        }
    }

    /// Closes the socket when the server has been silent too long (no CONNECTED, or missed heart-beats).
    private func startWatchdog(for connection: any WebSocketConnection) {
        background.append(Task { [weak self] in
            while !Task.isCancelled {
                guard let tick = await self?.watchdogTick() else { return }
                try? await Task.sleep(for: tick)
                guard !Task.isCancelled else { return }
                await self?.checkLiveness(of: connection)
            }
        })
    }

    private func watchdogTick() -> Duration {
        max((livenessLimit ?? timing.connectTimeout) / 4, .milliseconds(5))
    }

    private func checkLiveness(of connection: any WebSocketConnection) {
        guard self.connection === connection, let livenessLimit else { return }
        if ContinuousClock.now - lastReceived > livenessLimit {
            connection.close()
        }
    }

    private func startHeartbeats(every interval: Duration, on connection: any WebSocketConnection) {
        background.append(Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled else { return }
                try? await connection.send(StompWireFormat.heartbeat)
            }
        })
    }
}
