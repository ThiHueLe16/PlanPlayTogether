import Foundation
@testable import PlanPlayTogether

/// A socket the test drives: it hands out subscription streams, records SEND frames and lets the test deliver
/// events, user errors and connection states. With `echo`, every chat message sent comes back on the messages
/// topic like the server's broadcast.
actor FakeRealtimeClient: RealtimeClient {
    struct Sent: Sendable {
        let destination: String
        let body: Data
    }

    typealias Echo = @Sendable (SendMessageBody) -> ChatMessage?

    private var subscribers: [String: [AsyncThrowingStream<RealtimeEvent, any Error>.Continuation]] = [:]
    private var errorObservers: [AsyncStream<APIServerError>.Continuation] = []
    private var stateObservers: [AsyncStream<RealtimeConnectionState>.Continuation] = []
    private var state: RealtimeConnectionState
    private(set) var sent: [Sent] = []
    private var echo: Echo?

    init(connected: Bool = true, echo: Echo? = nil) {
        state = connected ? .connected : .reconnecting
        self.echo = echo
    }

    // MARK: RealtimeClient

    func subscribe(_ destination: String) -> AsyncThrowingStream<RealtimeEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream<RealtimeEvent, any Error>.makeStream()
        subscribers[destination, default: []].append(continuation)
        return stream
    }

    func send<Body: Encodable & Sendable>(_ body: Body, to destination: String) async throws(RealtimeError) {
        guard state == .connected else { throw .notConnected }
        let data: Data
        do {
            data = try JSONCoding.encoder().encode(body)
        } catch {
            throw .invalidPayload
        }
        sent.append(Sent(destination: destination, body: data))
        if let echo, let message = body as? SendMessageBody, let answer = echo(message),
           let planId = destination.split(separator: "/").dropFirst(2).first {
            deliver(.message(ChatTestData.json(answer)), to: PlanTopics.messages(planId: String(planId)))
        }
    }

    func userErrors() -> AsyncStream<APIServerError> {
        let (stream, continuation) = AsyncStream<APIServerError>.makeStream()
        errorObservers.append(continuation)
        return stream
    }

    func stateUpdates() -> AsyncStream<RealtimeConnectionState> {
        let (stream, continuation) = AsyncStream<RealtimeConnectionState>.makeStream()
        continuation.yield(state)
        stateObservers.append(continuation)
        return stream
    }

    // MARK: Test controls

    func subscriberCount(_ destination: String) -> Int {
        subscribers[destination]?.count ?? 0
    }

    var observerCount: Int { errorObservers.count + stateObservers.count }

    func deliver(_ event: RealtimeEvent, to destination: String) {
        for subscriber in subscribers[destination] ?? [] { subscriber.yield(event) }
    }

    func deliver(_ message: ChatMessage, to destination: String) {
        deliver(.message(ChatTestData.json(message)), to: destination)
    }

    func refuse(_ destination: String, with error: APIServerError) {
        for subscriber in subscribers.removeValue(forKey: destination) ?? [] {
            subscriber.finish(throwing: RealtimeError.refused(error))
        }
    }

    func emitUserError(_ error: APIServerError) {
        for observer in errorObservers { observer.yield(error) }
    }

    func setState(_ state: RealtimeConnectionState) {
        self.state = state
        for observer in stateObservers { observer.yield(state) }
    }

    func setEcho(_ echo: Echo?) {
        self.echo = echo
    }

    func sent(to destination: String) -> [Data] {
        sent.filter { $0.destination == destination }.map(\.body)
    }
}
