import Foundation

/// The chat calls (contract §9).
enum ChatEndpoints {
    static func messages(planId: String, page: PageRequest) -> Endpoint<CursorPage<ChatMessage>> {
        Endpoint(.get, "/plans/\(planId)/messages", query: page.queryItems)
    }

    /// The fallback while the socket is down; a resent `clientMsgId` answers with the original message.
    static func send(planId: String, _ body: SendMessageBody) -> Endpoint<ChatMessage> {
        Endpoint(.post, "/plans/\(planId)/messages", body: body)
    }

    static func markRead(planId: String, messageId: String) -> Endpoint<EmptyResponse> {
        Endpoint(.post, "/plans/\(planId)/messages/read", body: MarkReadBody(lastReadMessageId: messageId))
    }
}
