/// A plan's chat over REST. Live messages come over the socket (`RealtimeClient`).
protocol ChatRepository: Sendable {
    /// A page of messages, newest first.
    func messages(planId: String, page: PageRequest) async throws(APIError) -> CursorPage<ChatMessage>

    /// Sends a message when the socket can't; idempotent by `body.clientMsgId`.
    func send(planId: String, _ body: SendMessageBody) async throws(APIError) -> ChatMessage

    /// Moves my read marker (it never moves back).
    func markRead(planId: String, messageId: String) async throws(APIError)
}
