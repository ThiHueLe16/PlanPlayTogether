import Foundation
import Testing
@testable import PlanPlayTogether

struct WebSocketClientTests {
    private struct Draft: Codable, Equatable, Sendable {
        let clientMsgId: String
        let type: String
        let body: String
    }

    private static let baseURL = URL(string: "http://localhost:8080/api/v1")!
    private static let socketURL = URL(string: "ws://localhost:8080/ws")!
    private static let tokens = AuthTokens(
        accessToken: "access-1", refreshToken: "refresh-1", accessTokenExpiresAt: .now.addingTimeInterval(600))
    private static let expiringTokens = AuthTokens(
        accessToken: "access-1", refreshToken: "refresh-1", accessTokenExpiresAt: .now.addingTimeInterval(5))
    private static let otherUser = AuthTokens(
        accessToken: "access-9", refreshToken: "refresh-9", accessTokenExpiresAt: .now.addingTimeInterval(600))
    private static let refreshAnswer =
        #"{"accessToken":"access-2","refreshToken":"refresh-2","expiresIn":900,"user":{},"isNewUser":false}"#
    private static let fast = RealtimeTiming(
        heartbeat: .zero, connectTimeout: .seconds(1), missedHeartbeats: 2,
        reconnectBase: .milliseconds(10), reconnectMax: .milliseconds(80), healthyAfter: .seconds(5), linger: .zero)

    private struct Harness {
        let client: WebSocketClient
        let session: AuthSession
        let connector: FakeWebSocketConnector
        let transport: ScriptedTransport
        let store: InMemoryTokenStore
        let sessionEnded: CallCounter
    }

    private func harness(
        tokens: AuthTokens? = Self.tokens, timing: RealtimeTiming = Self.fast,
        refreshGate: Gate? = nil, refreshStatus: Int = 200
    ) -> Harness {
        let transport = ScriptedTransport { request in
            await refreshGate?.pass()
            return refreshStatus == 200
                ? ScriptedTransport.reply(200, Self.refreshAnswer, for: request)
                : ScriptedTransport.reply(refreshStatus, ScriptedTransport.errorBody("UNAUTHENTICATED"), for: request)
        }
        let store = InMemoryTokenStore(tokens)
        let session = AuthSession(store: store, baseURL: Self.baseURL, transport: transport)
        let connector = FakeWebSocketConnector()
        let sessionEnded = CallCounter()
        let client = WebSocketClient(
            url: Self.socketURL, session: session, connector: connector, timing: timing,
            onSessionEnded: { sessionEnded.increment() })
        return Harness(
            client: client, session: session, connector: connector, transport: transport, store: store,
            sessionEnded: sessionEnded)
    }

    /// Plays Spring's broker: answers CONNECT (no RECEIPTs, like the real one) and waits for the SUBSCRIBEs.
    @discardableResult
    private func accept(
        _ socket: FakeWebSocket, subscriptions: Int, heartBeat: String = "0,0"
    ) async throws -> [StompFrame] {
        try await eventually("CONNECT") { socket.frames("CONNECT").count == 1 }
        socket.deliver(StompFrame("CONNECTED", headers: [StompHeader("version", "1.2"), StompHeader("heart-beat", heartBeat)]))
        try await eventually("\(subscriptions) SUBSCRIBE") { socket.topicSubscribes.count == subscriptions }
        return socket.topicSubscribes
    }

    private static func error(_ code: String, receiptID: String? = nil) -> StompFrame {
        var headers = [StompHeader("message", code)]
        if let receiptID { headers.append(StompHeader("receipt-id", receiptID)) }
        return StompFrame("ERROR", headers: headers, body: Data(ScriptedTransport.errorBody(code).utf8))
    }

    private static func message(to subscribe: StompFrame, _ json: String) -> StompFrame {
        StompFrame("MESSAGE", headers: [
            StompHeader("subscription", subscribe[header: "id"]!),
            StompHeader("destination", subscribe[header: "destination"]!),
        ], body: Data(json.utf8))
    }

    // MARK: Connecting and routing

    @Test func connectsWithTheBearerTokenAndRoutesMessagesToTheirSubscription() async throws {
        let h = harness()
        let messages = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let activity = EventRecorder(await h.client.subscribe("/topic/plans/p1/activity"))
        let socket = try await h.connector.connection(0)

        let subscribes = try await accept(socket, subscriptions: 2)

        let connect = try #require(socket.frames("CONNECT").first)
        #expect(connect[header: "accept-version"] == "1.2")
        #expect(connect[header: "Authorization"] == "Bearer access-1")
        #expect(connect[header: "host"] == "localhost")
        #expect(connect[header: "heart-beat"] == "0,0")
        #expect(!String(describing: connect).contains("access-1"))
        #expect(subscribes.map { $0[header: "destination"] } == ["/topic/plans/p1/messages", "/topic/plans/p1/activity"])
        #expect(socket.frames("SUBSCRIBE").contains { $0[header: "destination"] == "/user/queue/errors" })
        // No RECEIPT needed: `.subscribed` follows the written SUBSCRIBE.
        try await eventually("subscribed") { messages.subscribedCount == 1 && activity.subscribedCount == 1 }
        #expect(await h.client.state == .connected)

        socket.deliver(Self.message(to: subscribes[0], #"{"id":"m1"}"#))

        try await eventually("message") { messages.events == [.subscribed, .message(Data(#"{"id":"m1"}"#.utf8))] }
        #expect(activity.events == [.subscribed])
    }

    @Test func destinationsAreLowerCasedLikeTheServersPlanIds() async throws {
        let h = harness()
        _ = EventRecorder(await h.client.subscribe("/topic/plans/0193ABCD-EF/messages"))
        let subscribes = try await accept(try await h.connector.connection(0), subscriptions: 1)
        #expect(subscribes.first?[header: "destination"] == "/topic/plans/0193abcd-ef/messages")
    }

    @Test func subscribingWhileConnectedSendsExactlyOneSubscribe() async throws {
        let h = harness()
        _ = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 1)

        let later = EventRecorder(await h.client.subscribe("/topic/plans/p2/messages"))

        try await eventually("subscribed") { later.subscribedCount == 1 }
        #expect(socket.topicSubscribes.count == 2)
        #expect(h.connector.count == 1)
    }

    @Test func reconnectsAfterADropAndResubscribesEverything() async throws {
        let h = harness()
        let first = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let second = EventRecorder(await h.client.subscribe("/topic/plans/p2/messages"))
        try await accept(try await h.connector.connection(0), subscriptions: 2)
        try await eventually("subscribed") { first.subscribedCount == 1 && second.subscribedCount == 1 }

        try await h.connector.connection(0).drop()

        try await accept(try await h.connector.connection(1), subscriptions: 2)
        try await eventually("subscribed again") { first.subscribedCount == 2 && second.subscribedCount == 2 }
        #expect(first.end == nil)
    }

    // MARK: Refusals and server drops

    @Test func aRefusedSubscriptionEndsOnlyThatStream() async throws {
        let h = harness()
        let allowed = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let refused = EventRecorder(await h.client.subscribe("/topic/plans/p2/messages"))
        let socket = try await h.connector.connection(0)
        let subscribes = try await accept(socket, subscriptions: 2)
        let refusedID = try #require(subscribes.first { $0[header: "destination"] == "/topic/plans/p2/messages" }?[header: "receipt"])

        socket.deliver(Self.error("NOT_PLAN_MEMBER", receiptID: refusedID))

        try await eventually("refused") { refused.end != nil }
        guard case .failed(.refused(let error)) = refused.end else {
            Issue.record("Expected a refusal, got \(String(describing: refused.end))")
            return
        }
        #expect(error.code == .notPlanMember)
        let again = try await accept(try await h.connector.connection(1), subscriptions: 1)
        #expect(again.first?[header: "destination"] == "/topic/plans/p1/messages")
        try await eventually("allowed subscribed again") { allowed.subscribedCount == 2 }
        #expect(allowed.end == nil)
    }

    @Test func notBeingAMemberEndsEveryTopicOfThatPlanWithOneReconnect() async throws {
        let h = harness()
        let messages = EventRecorder(await h.client.subscribe("/topic/plans/aaaa/messages"))
        let activity = EventRecorder(await h.client.subscribe("/topic/plans/aaaa/activity"))
        let other = EventRecorder(await h.client.subscribe("/topic/plans/bbbb/messages"))
        let socket = try await h.connector.connection(0)
        let subscribes = try await accept(socket, subscriptions: 3)
        let refusedID = try #require(subscribes.first { $0[header: "destination"] == "/topic/plans/aaaa/messages" }?[header: "receipt"])

        socket.deliver(Self.error("NOT_PLAN_MEMBER", receiptID: refusedID))

        try await eventually("plan streams ended") { messages.end != nil && activity.end != nil }
        let again = try await accept(try await h.connector.connection(1), subscriptions: 1)
        #expect(again.first?[header: "destination"] == "/topic/plans/bbbb/messages")
        try await Task.sleep(for: .milliseconds(100))
        #expect(h.connector.count == 2)
        #expect(other.end == nil)
    }

    @Test func aHeartbeatGapOfJustOverTwoIntervalsIsTolerated() async throws {
        var timing = Self.fast
        timing.heartbeat = .milliseconds(40)
        timing.missedHeartbeats = RealtimeTiming.standard.missedHeartbeats
        let h = harness(timing: timing)
        _ = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 1, heartBeat: "40,40")

        // Like Spring after a message: the next heart-beat comes just over 2 intervals later (limit 3 × 40 ms).
        for _ in 0..<3 {
            try await Task.sleep(for: .milliseconds(90))
            socket.deliver(Data("\n".utf8))
        }

        #expect(!socket.isClosed)
        #expect(h.connector.count == 1)
    }

    @Test func aRefusalWithoutReceiptReconnectsAndKeepsTheStreams() async throws {
        let h = harness()
        let recorder = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 1)

        socket.deliver(Self.error("FORBIDDEN"))

        try await accept(try await h.connector.connection(1), subscriptions: 1)
        try await eventually("subscribed again") { recorder.subscribedCount == 2 }
        #expect(recorder.end == nil)
    }

    @Test func theServerDroppingAPlanEndsThatPlansStreamsAndReportsIt() async throws {
        let h = harness()
        let errors = await h.client.userErrors()
        let gone = EventRecorder(await h.client.subscribe("/topic/plans/aaaa/messages"))
        let goneActivity = EventRecorder(await h.client.subscribe("/topic/plans/aaaa/activity"))
        let kept = EventRecorder(await h.client.subscribe("/topic/plans/bbbb/messages"))
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 3)
        let errorsSubscription = try #require(socket.frames("SUBSCRIBE").first { $0[header: "destination"] == "/user/queue/errors" })

        let body = #"{"code":"NOT_PLAN_MEMBER","message":"You left","details":{"planId":"AAAA"},"traceId":"t"}"#
        socket.deliver(Self.message(to: errorsSubscription, body))

        try await eventually("plan streams ended") { gone.end != nil && goneActivity.end != nil }
        #expect(kept.end == nil)
        var iterator = errors.makeAsyncIterator()
        #expect(await iterator.next()?.code == .notPlanMember)
        #expect(socket.isClosed == false)
    }

    // MARK: Backoff

    @Test func repeatedServerErrorsBackOffMoreEachTime() async throws {
        let h = harness()
        _ = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        var erroredAt: [ContinuousClock.Instant] = []
        for index in 0..<4 {
            let socket = try await h.connector.connection(index)
            try await accept(socket, subscriptions: 1)
            erroredAt.append(.now)
            socket.deliver(Self.error("INTERNAL_ERROR"))
        }
        _ = try await h.connector.connection(4)

        // The pause between the ERROR and the next connect: 10, 20, 40, 80 ms (±20 %). An ERROR right after
        // CONNECTED must not reset the backoff.
        let opened = h.connector.openedAt
        let pauses = (0..<4).map { opened[$0 + 1] - erroredAt[$0] }
        #expect(pauses.allSatisfy { $0 >= .milliseconds(7) })
        #expect(pauses[3] >= .milliseconds(60)) // a reset backoff would pause ~10 ms here
    }

    @Test func aSecondTokenExpiredInARowWaitsBeforeRefreshingAgain() async throws {
        let h = harness()
        _ = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let first = try await h.connector.connection(0)
        try await accept(first, subscriptions: 1)
        first.deliver(Self.error("TOKEN_EXPIRED"))

        let second = try await h.connector.connection(1)
        try await accept(second, subscriptions: 1)
        #expect(second.frames("CONNECT").first?[header: "Authorization"] == "Bearer access-2")
        second.deliver(Self.error("TOKEN_EXPIRED"))

        _ = try await h.connector.connection(2)
        let opened = h.connector.openedAt
        #expect(opened[2] - opened[1] >= .milliseconds(8))
        #expect(h.transport.requests(to: "/auth/refresh").count == 2)
    }

    // MARK: Session

    @Test func tokenExpiredRefreshesAndReconnectsWithTheNewToken() async throws {
        let h = harness()
        let recorder = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 1)

        socket.deliver(Self.error("TOKEN_EXPIRED"))

        let next = try await h.connector.connection(1)
        try await accept(next, subscriptions: 1)
        #expect(next.frames("CONNECT").first?[header: "Authorization"] == "Bearer access-2")
        #expect(h.store.load()?.refreshToken == "refresh-2")
        try await eventually("subscribed again") { recorder.subscribedCount == 2 }
    }

    @Test func aRefusedRefreshAfterTokenExpiredEndsTheSessionOnce() async throws {
        let h = harness(refreshStatus: 401)
        let recorder = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 1)

        socket.deliver(Self.error("TOKEN_EXPIRED"))

        try await eventually("ended") { recorder.end == .failed(.sessionEnded) }
        #expect(h.sessionEnded.value == 1)
        #expect(h.store.load() == nil)
    }

    @Test func unauthenticatedEndsTheSession() async throws {
        let h = harness()
        let recorder = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        try await eventually("CONNECT") { socket.frames("CONNECT").count == 1 }

        socket.deliver(Self.error("UNAUTHENTICATED"))

        try await eventually("ended") { recorder.end == .failed(.sessionEnded) }
        #expect(h.sessionEnded.value == 1)
        #expect(h.store.load() == nil)
    }

    @Test func signedOutNeverConnects() async throws {
        let h = harness(tokens: nil)
        let recorder = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))

        try await eventually("ended") { recorder.end == .failed(.sessionEnded) }
        #expect(h.connector.count == 0)
    }

    @Test func signOutDuringARefreshNeverEndsTheNextUsersStreams() async throws {
        let gate = Gate()
        let h = harness(refreshGate: gate)
        _ = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 1)
        socket.deliver(Self.error("TOKEN_EXPIRED"))
        await gate.waitUntilReached()

        await h.client.stop()
        await h.session.signIn(Self.otherUser)
        let next = EventRecorder(await h.client.subscribe("/topic/plans/p9/messages"))
        let nextSocket = try await h.connector.connection(1)
        try await accept(nextSocket, subscriptions: 1)
        gate.open()

        try await eventually("subscribed") { next.subscribedCount == 1 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(next.end == nil)
        #expect(nextSocket.frames("CONNECT").first?[header: "Authorization"] == "Bearer access-9")
    }

    @Test func signOutWhileConnectingLeavesNoStaleSessionPin() async throws {
        let gate = Gate()
        let h = harness(tokens: Self.expiringTokens, refreshGate: gate)
        _ = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        await gate.waitUntilReached() // the first connect waits for a proactive refresh

        await h.client.stop()
        await h.session.signIn(Self.otherUser)
        let next = EventRecorder(await h.client.subscribe("/topic/plans/p9/messages"))
        gate.open()
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 1)

        socket.drop()
        try await accept(try await h.connector.connection(1), subscriptions: 1)
        try await eventually("subscribed again") { next.subscribedCount == 2 }
        #expect(next.end == nil)
    }

    // MARK: Lifecycle

    @Test func cancellingTheLastSubscriptionUnsubscribesAndCloses() async throws {
        let h = harness()
        let recorder = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        let subscribes = try await accept(socket, subscriptions: 1)
        try await eventually("subscribed") { recorder.subscribedCount == 1 }

        recorder.cancel()

        try await eventually("closed") { socket.isClosed }
        #expect(socket.frames("UNSUBSCRIBE").first?[header: "id"] == subscribes.first?[header: "id"])
        try await eventually("idle") { await h.client.state == .idle }
        #expect(h.connector.count == 1)
    }

    @Test func aNewSubscriptionWithinTheLingerReusesTheSocket() async throws {
        var timing = Self.fast
        timing.linger = .milliseconds(300)
        let h = harness(timing: timing)
        let first = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 1)

        first.cancel()
        try await eventually("unsubscribed") { socket.frames("UNSUBSCRIBE").count == 1 }
        let second = EventRecorder(await h.client.subscribe("/topic/plans/p2/messages"))

        try await eventually("subscribed") { second.subscribedCount == 1 }
        #expect(!socket.isClosed)
        #expect(h.connector.count == 1)
    }

    @Test func suspendClosesTheSocketAndResumeResubscribes() async throws {
        let h = harness()
        let recorder = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 1)
        try await eventually("subscribed") { recorder.subscribedCount == 1 }

        await h.client.suspend()
        #expect(socket.isClosed)
        #expect(await h.client.state == .suspended)

        await h.client.resume()
        try await accept(try await h.connector.connection(1), subscriptions: 1)
        try await eventually("subscribed again") { recorder.subscribedCount == 2 }
        #expect(recorder.end == nil)
    }

    @Test func subscribingWhileSuspendedWaitsForResume() async throws {
        let h = harness()
        await h.client.suspend()
        _ = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))

        #expect(await h.client.state == .suspended)
        try await Task.sleep(for: .milliseconds(30))
        #expect(h.connector.count == 0)

        await h.client.resume()
        try await accept(try await h.connector.connection(0), subscriptions: 1)
    }

    @Test func stopEndsEveryStream() async throws {
        let h = harness()
        let recorder = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        try await accept(try await h.connector.connection(0), subscriptions: 1)

        await h.client.stop()

        try await eventually("finished") { recorder.end == .finished }
        #expect(try await h.connector.connection(0).isClosed)
    }

    // MARK: Sending and heart-beats

    @Test func sendWritesAJSONSendFrameAndFailsWhileOffline() async throws {
        let h = harness()
        let draft = Draft(clientMsgId: "c1", type: "TEXT", body: "Hi: there")
        await #expect(throws: RealtimeError.notConnected) {
            try await h.client.send(draft, to: "/app/plans/p1/messages")
        }

        _ = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 1)
        try await eventually("connected") { await h.client.state == .connected }

        try await h.client.send(draft, to: "/app/plans/p1/messages")

        let send = try #require(socket.frames("SEND").first)
        #expect(send[header: "destination"] == "/app/plans/p1/messages")
        #expect(send[header: "content-type"] == "application/json")
        #expect(send[header: "content-length"] == String(send.body.count))
        #expect(try JSONDecoder().decode(Draft.self, from: send.body) == draft)
    }

    @Test func sendsHeartbeatsAndReconnectsWhenTheServerGoesSilent() async throws {
        var timing = Self.fast
        timing.heartbeat = .milliseconds(30)
        let h = harness(timing: timing)
        _ = EventRecorder(await h.client.subscribe("/topic/plans/p1/messages"))
        let socket = try await h.connector.connection(0)
        try await accept(socket, subscriptions: 1, heartBeat: "30,30")
        #expect(socket.frames("CONNECT").first?[header: "heart-beat"] == "30,30")

        try await eventually("heart-beats sent") { socket.sentHeartbeats >= 1 }
        // The fake server sends nothing: after two missed intervals the client gives up on this socket.
        try await eventually("silent socket closed") { socket.isClosed }
        _ = try await h.connector.connection(1)
    }
}
