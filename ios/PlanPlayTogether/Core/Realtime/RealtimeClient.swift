/// What features use of the realtime socket; `WebSocketClient` in the app, a fake in feature tests.
protocol RealtimeClient: Sendable {
    /// Subscribes to a destination such as `/topic/plans/{planId}/messages`. Cancel the consuming task to end it.
    func subscribe(_ destination: String) async -> AsyncThrowingStream<RealtimeEvent, any Error>

    /// Writes a JSON SEND frame. Success only means *written*: the server may still refuse it (on
    /// `userErrors()`, or by closing the connection), so chat waits for the echo of its `clientMsgId` and falls
    /// back to REST when it does not come.
    func send<Body: Encodable & Sendable>(_ body: Body, to destination: String) async throws(RealtimeError)

    /// Envelopes from `/user/queue/errors`, e.g. a refused chat message (`details.clientMsgId`).
    func userErrors() async -> AsyncStream<APIServerError>

    /// The current connection state, then every change.
    func stateUpdates() async -> AsyncStream<RealtimeConnectionState>
}
