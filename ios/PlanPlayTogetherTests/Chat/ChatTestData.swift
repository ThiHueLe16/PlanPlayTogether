import Foundation
@testable import PlanPlayTogether

/// Messages, pages and wire JSON for the chat tests.
enum ChatTestData {
    static let planId = ChatFixtures.context.planId
    static let messagesTopic = PlanTopics.messages(planId: planId)
    static let activityTopic = PlanTopics.activity(planId: planId)
    static let sendDestination = PlanTopics.sendMessage(planId: planId)
    static let typingDestination = PlanTopics.typing(planId: planId)

    static func text(
        _ id: String, by sender: UserSummary = ChatFixtures.ben, body: String = "Hi", minute: Int = 0,
        clientMsgId: String? = nil
    ) -> ChatMessage {
        ChatMessage(
            id: id, clientMsgId: clientMsgId ?? "c-\(id)", type: .text, sender: sender, body: body,
            createdAt: ChatFixtures.time(minute))
    }

    /// What the server answers to a sent body: my message, at `minute`.
    static func answer(to body: SendMessageBody, id: String = "m-sent", minute: Int = 3000) -> ChatMessage {
        ChatMessage(
            id: id, clientMsgId: body.clientMsgId, type: body.type, sender: ChatFixtures.anna, body: body.body,
            imageUrl: body.mediaId.map { URL(string: "https://example.com/\($0)")! }, createdAt: ChatFixtures.time(minute))
    }

    /// Newest first, as the server sends pages.
    static func page(_ oldestFirst: [ChatMessage], nextCursor: String? = nil) -> CursorPage<ChatMessage> {
        CursorPage(items: oldestFirst.reversed(), nextCursor: nextCursor)
    }

    /// A message as the server's JSON.
    static func json(_ message: ChatMessage) -> Data {
        var object: [String: Any] = [
            "id": message.id, "type": message.type.rawValue, "createdAt": message.createdAt.formatted(.iso8601),
        ]
        object["clientMsgId"] = message.clientMsgId
        object["body"] = message.body
        object["imageUrl"] = message.imageUrl?.absoluteString
        if let sender = message.sender {
            var user: [String: Any] = ["id": sender.id, "isFormerMember": sender.isFormerMember]
            user["handle"] = sender.handle
            user["displayName"] = sender.displayName
            object["sender"] = user
        }
        if let ref = message.ref {
            object["ref"] = ["type": ref.type, "id": ref.id]
        }
        return try! JSONSerialization.data(withJSONObject: object)
    }

    static func typing(by user: UserSummary) -> Data {
        let object: [String: Any] = [
            "type": "TYPING", "actor": ["id": user.id, "displayName": user.displayName ?? "", "isFormerMember": false],
        ]
        return try! JSONSerialization.data(withJSONObject: object)
    }

    static func activity(_ type: PlanActivityType, entityId: String? = nil, actor: String = "u-ben") -> Data {
        var object: [String: Any] = ["type": type.rawValue, "actor": ["id": actor, "isFormerMember": false]]
        object["entityId"] = entityId
        return try! JSONSerialization.data(withJSONObject: object)
    }

    static func decodeSent(_ data: Data) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    /// A refusal on `/user/queue/errors` for a message sent over the socket.
    static func refusal(_ code: APIErrorCode, status: Int, clientMsgId: String) -> APIServerError {
        APIServerError(
            status: status, code: code, message: "Slow down.",
            details: .object(["clientMsgId": .string(clientMsgId)]), traceId: nil, retryAfterSeconds: nil)
    }
}
