import Foundation
import os
import Testing
@testable import PlanPlayTogether

@MainActor
struct ChatViewModelTests {
    private func makeViewModel(
        repository: MockChatRepository = MockChatRepository(),
        realtime: FakeRealtimeClient = FakeRealtimeClient(),
        uploader: MockMediaUploader = MockMediaUploader(),
        me: String? = ChatFixtures.anna.id,
        echoTimeout: Duration = .seconds(5),
        clock: TestClock = TestClock()
    ) -> ChatViewModel {
        ChatViewModel(
            context: ChatFixtures.context,
            services: ChatServices(
                repository: repository, realtime: realtime, currentUser: MockCurrentUser(id: me), uploader: uploader),
            echoTimeout: echoTimeout,
            now: { clock.now })
    }

    /// Loads, then follows the socket in the background (cancel the task to stop).
    private func start(_ viewModel: ChatViewModel, _ realtime: FakeRealtimeClient) async throws -> Task<Void, Never> {
        await viewModel.load()
        let runner = Task { await viewModel.run() }
        try await eventually("following the socket") {
            let messages = await realtime.subscriberCount(ChatTestData.messagesTopic)
            let activity = await realtime.subscriberCount(ChatTestData.activityTopic)
            let observers = await realtime.observerCount
            return messages == 1 && activity == 1 && observers == 2
        }
        return runner
    }

    private func photoFiles(_ count: Int) -> [URL] {
        (0..<count).map { _ in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("chat-test-\(UUID().uuidString).jpg")
            FileManager.default.createFile(atPath: url.path, contents: Data([0xFF, 0xD8]))
            return url
        }
    }

    // MARK: Loading

    @Test func loadsTheNewestMessagesOldestFirstAndMarksThemRead() async {
        let repository = MockChatRepository()
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()

        #expect(viewModel.state.value?.messages == ChatFixtures.messages)
        #expect(viewModel.myId == "u-anna")
        #expect(repository.calls.pages == [PageRequest(limit: 50)])
        #expect(repository.calls.read == ["m-06"])
    }

    @Test func anEmptyChatMarksNothingRead() async {
        let repository = MockChatRepository(onMessages: { _ throws(APIError) in ChatTestData.page([]) })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()

        #expect(viewModel.state.value?.isEmpty == true)
        #expect(viewModel.rows.isEmpty)
        #expect(repository.calls.read.isEmpty)
    }

    @Test func aFailedFirstLoadCanBeTriedAgain() async {
        let attempts = CallCounter()
        let repository = MockChatRepository(onMessages: { _ throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw .transport(.timedOut) }
            return ChatFixtures.newestPage
        })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()
        guard case .failed(let problem) = viewModel.state else {
            Issue.record("expected a failure")
            return
        }
        #expect(problem.canRetry)

        await viewModel.load()
        #expect(viewModel.state.value?.messages.count == 6)
    }

    @Test func whenNoLongerAMemberNothingCanBeSent() async {
        let repository = MockChatRepository(onMessages: { _ throws(APIError) in
            throw ServerErrors.make(.notPlanMember, status: 403)
        })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()
        viewModel.draft = "Hello?"

        guard case .failed(let problem) = viewModel.state else {
            Issue.record("expected a failure")
            return
        }
        #expect(!problem.canRetry)
        #expect(viewModel.isUnavailable)
        #expect(!viewModel.canSend)
    }

    @Test func olderMessagesLoadFromTheCursor() async {
        let older = [ChatTestData.text("m-a", minute: -20), ChatTestData.text("m-b", minute: -10)]
        let repository = MockChatRepository(onMessages: { page throws(APIError) in
            page.cursor == nil ? CursorPage(items: ChatFixtures.messages.reversed(), nextCursor: "c-1")
                : ChatTestData.page(older)
        })
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()
        #expect(viewModel.state.value?.hasOlder == true)

        await viewModel.loadOlder()

        #expect(viewModel.state.value?.messages.map(\.id).prefix(3) == ["m-a", "m-b", "m-01"])
        #expect(viewModel.state.value?.hasOlder == false)
        #expect(repository.calls.pages == [PageRequest(limit: 50), PageRequest(cursor: "c-1", limit: 50)])
    }

    @Test func aFailedOlderPageSaysWhyAndKeepsTheChat() async {
        let repository = MockChatRepository(onMessages: { page throws(APIError) in
            if page.cursor != nil { throw .transport(.notConnectedToInternet) }
            return CursorPage(items: ChatFixtures.messages.reversed(), nextCursor: "c-1")
        })
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()

        await viewModel.loadOlder()

        #expect(viewModel.olderProblem == "Check your connection and try again.")
        #expect(viewModel.state.value?.messages.count == 6)
        #expect(viewModel.state.value?.hasOlder == true)
    }

    // MARK: Sending

    @Test func aMessageSentOverTheSocketIsConfirmedByItsEcho() async throws {
        let realtime = FakeRealtimeClient(echo: { ChatTestData.answer(to: $0) })
        let repository = MockChatRepository()
        let viewModel = makeViewModel(repository: repository, realtime: realtime)
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }

        viewModel.draft = "  See you at 9 \n"
        await viewModel.send()

        #expect(repository.calls.sent.isEmpty)
        #expect(viewModel.outgoing.isEmpty)
        #expect(viewModel.draft.isEmpty)
        #expect(viewModel.state.value?.newest?.body == "See you at 9")
        let frames = await realtime.sent(to: ChatTestData.sendDestination)
        #expect(frames.count == 1)
        let frame = ChatTestData.decodeSent(frames[0])
        #expect(frame["type"] as? String == "TEXT")
        #expect(frame["body"] as? String == "See you at 9")
        #expect((frame["clientMsgId"] as? String).map { $0 == $0.lowercased() } == true)
    }

    @Test func withoutTheSocketTheMessageGoesOverREST() async throws {
        let realtime = FakeRealtimeClient(connected: false)
        let repository = MockChatRepository()
        let viewModel = makeViewModel(repository: repository, realtime: realtime)
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }

        viewModel.draft = "Hi"
        await viewModel.send()

        #expect(repository.calls.sent.map(\.body) == ["Hi"])
        #expect(viewModel.outgoing.isEmpty)
        #expect(viewModel.state.value?.newest?.id == "m-sent")
        #expect(await realtime.sent.isEmpty)
    }

    @Test func withoutAnEchoInTimeRESTSendsTheSameMessageOnce() async throws {
        let realtime = FakeRealtimeClient()
        let repository = MockChatRepository()
        let viewModel = makeViewModel(repository: repository, realtime: realtime, echoTimeout: .milliseconds(20))
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }

        viewModel.draft = "Hi"
        await viewModel.send()

        let frames = await realtime.sent(to: ChatTestData.sendDestination)
        let socketId = ChatTestData.decodeSent(frames[0])["clientMsgId"] as? String
        #expect(repository.calls.sent.map(\.clientMsgId) == [socketId])
        #expect(viewModel.outgoing.isEmpty)

        // The late broadcast of the same message is not shown twice.
        await realtime.deliver(ChatTestData.answer(to: repository.calls.sent[0]), to: ChatTestData.messagesTopic)
        await realtime.deliver(ChatTestData.text("m-later", minute: 4000), to: ChatTestData.messagesTopic)
        try await eventually("the later message") { await viewModel.state.value?.newest?.id == "m-later" }
        #expect(viewModel.state.value?.messages.filter { $0.id == "m-sent" }.count == 1)
    }

    @Test func aMessageRefusedOnTheSocketFailsWithoutRESTAndCanBeTriedAgain() async throws {
        let realtime = FakeRealtimeClient()
        let repository = MockChatRepository()
        let viewModel = makeViewModel(repository: repository, realtime: realtime)
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }

        viewModel.draft = "Hi"
        let sending = Task { await viewModel.send() }
        try await eventually("the SEND frame") { await realtime.sent(to: ChatTestData.sendDestination).count == 1 }
        let frame = await realtime.sent(to: ChatTestData.sendDestination)[0]
        let clientMsgId = try #require(ChatTestData.decodeSent(frame)["clientMsgId"] as? String)
        // Refusals on the socket carry no HTTP status (the real client reads them as 0).
        await realtime.emitUserError(ChatTestData.refusal(.rateLimited, status: 0, clientMsgId: clientMsgId))
        await sending.value

        #expect(viewModel.outgoing.map(\.status) == [.failed("Slow down.", canRetry: true)])
        #expect(repository.calls.sent.isEmpty)

        await realtime.setEcho { ChatTestData.answer(to: $0) }
        await viewModel.retry(clientMsgId)

        #expect(viewModel.outgoing.isEmpty)
        let resent = await realtime.sent(to: ChatTestData.sendDestination)
        #expect(resent.compactMap { ChatTestData.decodeSent($0)["clientMsgId"] as? String } == [clientMsgId, clientMsgId])
    }

    @Test func aMessageThatFailedOfflineIsSentAgainWithTheSameId() async throws {
        let attempts = CallCounter()
        let realtime = FakeRealtimeClient(connected: false)
        let repository = MockChatRepository(onSend: { body throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw .transport(.notConnectedToInternet) }
            return ChatTestData.answer(to: body)
        })
        let viewModel = makeViewModel(repository: repository, realtime: realtime)
        await viewModel.load()

        viewModel.draft = "Hi"
        await viewModel.send()
        #expect(viewModel.outgoing.map(\.status) == [.failed("Check your connection and try again.", canRetry: true)])

        await viewModel.retry(viewModel.outgoing[0].clientMsgId)

        #expect(viewModel.outgoing.isEmpty)
        let ids = repository.calls.sent.map(\.clientMsgId)
        #expect(ids.count == 2 && ids[0] == ids[1])
    }

    @Test func aMessageTheServerCantAcceptIsOnlyRemovable() async throws {
        let realtime = FakeRealtimeClient(connected: false)
        let repository = MockChatRepository(onSend: { _ throws(APIError) in throw ServerErrors.invalidField("body") })
        let viewModel = makeViewModel(repository: repository, realtime: realtime)
        await viewModel.load()

        viewModel.draft = "Hi\u{202E}"
        await viewModel.send()

        guard case .failed(_, let canRetry) = viewModel.outgoing.first?.status else {
            Issue.record("expected a failed message")
            return
        }
        #expect(!canRetry)
        viewModel.discard(viewModel.outgoing[0].clientMsgId)
        #expect(viewModel.outgoing.isEmpty)
    }

    @Test func blankDraftsAreNotSent() async {
        let repository = MockChatRepository()
        let viewModel = makeViewModel(repository: repository, realtime: FakeRealtimeClient(connected: false))
        await viewModel.load()

        viewModel.draft = "   \n "
        await viewModel.send()

        #expect(!viewModel.canSend)
        #expect(repository.calls.sent.isEmpty)
        #expect(viewModel.outgoing.isEmpty)
    }

    // MARK: Photos

    @Test func photosAreUploadedThenSentInOrderAndTheirFilesDeleted() async {
        let uploader = MockMediaUploader()
        let repository = MockChatRepository(onSend: { body throws(APIError) in
            ChatTestData.answer(to: body, id: "m-\(body.mediaId ?? "")")
        })
        let viewModel = makeViewModel(
            repository: repository, realtime: FakeRealtimeClient(connected: false), uploader: uploader)
        await viewModel.load()
        let files = photoFiles(2)

        await viewModel.sendImages(files)

        #expect(uploader.kinds == [.chatImage, .chatImage])
        #expect(repository.calls.sent.map(\.mediaId) == ["m1", "m2"])
        #expect(repository.calls.sent.map(\.type) == [.image, .image])
        #expect(viewModel.outgoing.isEmpty)
        #expect(files.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
    }

    @Test func aPhotoThatFailedToUploadIsUploadedOnRetry() async {
        let uploader = MockMediaUploader { number throws(MediaUploadError) in
            if number == 1 { throw .transport(.timedOut) }
            return MockMediaUploader.media("m\(number)")
        }
        let repository = MockChatRepository()
        let viewModel = makeViewModel(
            repository: repository, realtime: FakeRealtimeClient(connected: false), uploader: uploader)
        await viewModel.load()

        await viewModel.sendImages(photoFiles(1))
        #expect(viewModel.outgoing.first?.status == .failed("The photo wasn't uploaded. Try again.", canRetry: true))
        #expect(repository.calls.sent.isEmpty)

        await viewModel.retry(viewModel.outgoing[0].clientMsgId)

        #expect(repository.calls.sent.map(\.mediaId) == ["m2"])
        #expect(viewModel.outgoing.isEmpty)
    }

    @Test func anUploadThatExpiredBeforeSendingIsUploadedAgain() async {
        let attempts = CallCounter()
        let uploader = MockMediaUploader()
        let repository = MockChatRepository(onSend: { body throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw ServerErrors.make(.mediaNotFound, status: 404) }
            return ChatTestData.answer(to: body)
        })
        let viewModel = makeViewModel(
            repository: repository, realtime: FakeRealtimeClient(connected: false), uploader: uploader)
        await viewModel.load()

        await viewModel.sendImages(photoFiles(1))
        #expect(viewModel.outgoing.first?.status == .failed("The photo wasn't sent.", canRetry: true))

        await viewModel.retry(viewModel.outgoing[0].clientMsgId)

        #expect(uploader.kinds.count == 2)
        #expect(repository.calls.sent.map(\.mediaId) == ["m1", "m2"])
        #expect(viewModel.outgoing.isEmpty)
    }

    // MARK: Live

    @Test func messagesFromOthersArriveLiveAndAreMarkedRead() async throws {
        let realtime = FakeRealtimeClient()
        let repository = MockChatRepository()
        let viewModel = makeViewModel(repository: repository, realtime: realtime)
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }

        await realtime.deliver(ChatTestData.text("m-07", minute: 2000), to: ChatTestData.messagesTopic)

        try await eventually("the new message") { await viewModel.state.value?.newest?.id == "m-07" }
        try await eventually("the read marker") { repository.calls.read == ["m-06", "m-07"] }
    }

    @Test func afterAReconnectWhatWasMissedIsFetched() async throws {
        let loads = CallCounter()
        let missed = ChatTestData.text("m-07", minute: 2000)
        let repository = MockChatRepository(onMessages: { _ throws(APIError) in
            loads.increment()
            return loads.value == 1 ? ChatFixtures.newestPage : ChatTestData.page(ChatFixtures.messages + [missed])
        })
        let realtime = FakeRealtimeClient()
        let viewModel = makeViewModel(repository: repository, realtime: realtime)
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }

        await realtime.deliver(.subscribed, to: ChatTestData.messagesTopic)

        try await eventually("the missed message") { await viewModel.state.value?.newest?.id == "m-07" }
        #expect(viewModel.state.value?.messages.count == 7)
    }

    @Test func aMessageWhoseAnswerWasLostIsConfirmedByTheNextLoad() async throws {
        let sentId = OSAllocatedUnfairLock<String?>(initialState: nil)
        let repository = MockChatRepository(
            onMessages: { _ throws(APIError) in
                guard let id = sentId.withLock({ $0 }) else { return ChatFixtures.newestPage }
                return ChatTestData.page(ChatFixtures.messages + [ChatTestData.text("m-mine", by: ChatFixtures.anna, minute: 3500, clientMsgId: id)])
            },
            onSend: { body throws(APIError) in
                sentId.withLock { $0 = body.clientMsgId }
                throw .transport(.networkConnectionLost)
            })
        let viewModel = makeViewModel(repository: repository, realtime: FakeRealtimeClient(connected: false))
        await viewModel.load()
        viewModel.draft = "Did this arrive?"
        await viewModel.send()
        #expect(viewModel.outgoing.first?.isFailed == true)

        await viewModel.load()

        #expect(viewModel.outgoing.isEmpty)
        #expect(viewModel.state.value?.newest?.id == "m-mine")
    }

    @Test func someoneTypingIsShownUntilTheirMessageArrives() async throws {
        let realtime = FakeRealtimeClient()
        let viewModel = makeViewModel(realtime: realtime)
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }

        await realtime.deliver(.message(ChatTestData.typing(by: ChatFixtures.anna)), to: ChatTestData.activityTopic)
        await realtime.deliver(.message(ChatTestData.typing(by: ChatFixtures.ben)), to: ChatTestData.activityTopic)

        try await eventually("Ben typing") { await viewModel.typingNames == ["Ben Okafor"] }
        #expect(viewModel.typingText == "Ben Okafor is typing…")

        await realtime.deliver(ChatTestData.text("m-07", by: ChatFixtures.ben, minute: 2000), to: ChatTestData.messagesTopic)
        try await eventually("Ben done") { await viewModel.typingNames.isEmpty }
    }

    @Test func typingIsSentAtMostEveryFewSeconds() async throws {
        let realtime = FakeRealtimeClient()
        let clock = TestClock()
        let viewModel = makeViewModel(realtime: realtime, clock: clock)
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }
        try await eventually("connected") { await viewModel.connection == .connected }

        viewModel.draft = "H"
        viewModel.draft = "Hi"
        try await eventually("one signal") { await realtime.sent(to: ChatTestData.typingDestination).count == 1 }

        clock.advance(by: 3)
        viewModel.draft = "Hi!"
        try await eventually("a second signal") { await realtime.sent(to: ChatTestData.typingDestination).count == 2 }
        #expect(ChatTestData.decodeSent(await realtime.sent(to: ChatTestData.typingDestination)[0]).isEmpty)
    }

    @Test func aRefusedSubscriptionMeansNoLongerAMember() async throws {
        let realtime = FakeRealtimeClient()
        let viewModel = makeViewModel(realtime: realtime)
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }

        await realtime.refuse(ChatTestData.messagesTopic, with: APIServerError(
            status: 403, code: .notPlanMember, message: "", details: nil, traceId: nil, retryAfterSeconds: nil))

        try await eventually("unavailable") { await viewModel.isUnavailable }
        #expect(viewModel.state.value != nil)
        viewModel.draft = "Hello?"
        #expect(!viewModel.canSend)
    }

    // MARK: Review follow-ups

    @Test func anOldEchoTimerDoesNotCutARetrysWaitShort() async throws {
        let realtime = FakeRealtimeClient()
        let repository = MockChatRepository()
        let viewModel = makeViewModel(repository: repository, realtime: realtime, echoTimeout: .milliseconds(600))
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }

        viewModel.draft = "Hi"
        let sending = Task { await viewModel.send() }
        try await eventually("the SEND frame") { await realtime.sent(to: ChatTestData.sendDestination).count == 1 }
        let frame = await realtime.sent(to: ChatTestData.sendDestination)[0]
        let clientMsgId = try #require(ChatTestData.decodeSent(frame)["clientMsgId"] as? String)
        await realtime.emitUserError(ChatTestData.refusal(.internalError, status: 0, clientMsgId: clientMsgId))
        await sending.value
        #expect(viewModel.outgoing.first?.status == .failed("Slow down.", canRetry: true))

        try await Task.sleep(for: .milliseconds(300))
        let retrying = Task { await viewModel.retry(clientMsgId) }
        // The first send's timer fires now; the retry's wait must go on.
        try await Task.sleep(for: .milliseconds(400))
        #expect(repository.calls.sent.isEmpty)

        await retrying.value
        #expect(repository.calls.sent.map(\.clientMsgId) == [clientMsgId])
        #expect(viewModel.outgoing.isEmpty)
    }

    @Test func aFailedReadMarkerIsSentAgainWithTheNextMessage() async throws {
        let attempts = CallCounter()
        let repository = MockChatRepository(onRead: { _ throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw .transport(.timedOut) }
        })
        let realtime = FakeRealtimeClient()
        let viewModel = makeViewModel(repository: repository, realtime: realtime)
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }

        await realtime.deliver(ChatTestData.text("m-07", minute: 2000), to: ChatTestData.messagesTopic)

        try await eventually("the marker again") { repository.calls.read == ["m-06", "m-07"] }
    }

    @Test func aPhotoNotReadyYetKeepsItsUploadForTheRetry() async {
        let attempts = CallCounter()
        let uploader = MockMediaUploader()
        let repository = MockChatRepository(onSend: { body throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw ServerErrors.make(.mediaNotReady, status: 422) }
            return ChatTestData.answer(to: body)
        })
        let viewModel = makeViewModel(
            repository: repository, realtime: FakeRealtimeClient(connected: false), uploader: uploader)
        await viewModel.load()

        await viewModel.sendImages(photoFiles(1))
        await viewModel.retry(viewModel.outgoing[0].clientMsgId)

        #expect(uploader.kinds.count == 1)
        #expect(repository.calls.sent.map(\.mediaId) == ["m1", "m1"])
    }

    @Test func removingOrLeavingDeletesFailedPhotos() async {
        let uploader = MockMediaUploader { _ throws(MediaUploadError) in throw .tooLarge }
        let viewModel = makeViewModel(realtime: FakeRealtimeClient(connected: false), uploader: uploader)
        await viewModel.load()
        let files = photoFiles(2)
        await viewModel.sendImages(files)
        #expect(viewModel.outgoing.map(\.status) == Array(repeating: .failed("This photo is too large.", canRetry: false), count: 2))

        viewModel.discard(viewModel.outgoing[0].clientMsgId)
        #expect(!FileManager.default.fileExists(atPath: files[0].path))
        #expect(FileManager.default.fileExists(atPath: files[1].path))

        viewModel.leave()
        #expect(viewModel.outgoing.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: files[1].path))
    }

    @Test func noTypingIsSentWhileDisconnected() async throws {
        let realtime = FakeRealtimeClient(connected: false)
        let viewModel = makeViewModel(realtime: realtime)
        let runner = try await start(viewModel, realtime)
        defer { runner.cancel() }
        try await eventually("the state") { await viewModel.connection == .reconnecting }

        viewModel.draft = "Hi"
        try await Task.sleep(for: .milliseconds(30))

        #expect(await realtime.sent.isEmpty)
    }

    @Test func otherRefusedInputSaysWhatTheServerSays() async {
        let repository = MockChatRepository(onSend: { _ throws(APIError) in throw ServerErrors.invalidField("clientMsgId") })
        let viewModel = makeViewModel(repository: repository, realtime: FakeRealtimeClient(connected: false))
        await viewModel.load()

        viewModel.draft = "Hi"
        await viewModel.send()

        #expect(viewModel.outgoing.first?.status == .failed("Server says no.", canRetry: false))
    }
}
