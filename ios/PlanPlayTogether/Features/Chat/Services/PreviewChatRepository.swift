import Foundation

/// For SwiftUI previews: the fixture chat; sending answers at once.
struct PreviewChatRepository: ChatRepository {
    var page = ChatFixtures.newestPage

    func messages(planId: String, page request: PageRequest) async throws(APIError) -> CursorPage<ChatMessage> {
        page
    }

    func send(planId: String, _ body: SendMessageBody) async throws(APIError) -> ChatMessage {
        ChatMessage(
            id: "preview-\(body.clientMsgId)", clientMsgId: body.clientMsgId, type: body.type,
            sender: ChatFixtures.anna, body: body.body, createdAt: .now)
    }

    func markRead(planId: String, messageId: String) async throws(APIError) {}
}
