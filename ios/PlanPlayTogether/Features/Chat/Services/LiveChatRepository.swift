struct LiveChatRepository: ChatRepository {
    let api: APIClient

    func messages(planId: String, page: PageRequest) async throws(APIError) -> CursorPage<ChatMessage> {
        try await api.send(ChatEndpoints.messages(planId: planId, page: page))
    }

    func send(planId: String, _ body: SendMessageBody) async throws(APIError) -> ChatMessage {
        try await api.send(ChatEndpoints.send(planId: planId, body))
    }

    func markRead(planId: String, messageId: String) async throws(APIError) {
        _ = try await api.send(ChatEndpoints.markRead(planId: planId, messageId: messageId))
    }
}
