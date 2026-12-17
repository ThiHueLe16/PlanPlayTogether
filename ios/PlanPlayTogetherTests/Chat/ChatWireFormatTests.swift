import Foundation
import Testing
@testable import PlanPlayTogether

struct ChatWireFormatTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONCoding.decoder().decode(type, from: Data(json.utf8))
    }

    private func encode(_ value: some Encodable) throws -> String {
        String(decoding: try JSONCoding.encoder().encode(value), as: UTF8.self)
    }

    @Test func decodesAPageOfMessages() throws {
        let page = try decode(CursorPage<ChatMessage>.self, """
        {"items": [
          {"id": "m-2", "clientMsgId": "6f1c3a52-0000-4000-8000-000000000001", "type": "IMAGE",
           "sender": {"id": "u-ben", "displayName": "Ben", "isFormerMember": false},
           "imageUrl": "https://s3.example.com/chat/m-2?sig=abc", "createdAt": "2026-12-16T18:03:00.123456Z"},
          {"id": "m-1", "type": "SYSTEM", "body": "Maya joined the plan", "ref": {"type": "MEMBER", "id": "u-maya"},
           "createdAt": "2026-12-16T18:00:00Z"}
        ], "nextCursor": "abc"}
        """)

        let image = page.items[0]
        #expect(image.type == .image)
        #expect(image.sender?.id == "u-ben")
        #expect(image.imageUrl != nil)
        #expect(image.body == nil)
        #expect(!image.isSystem)
        let system = page.items[1]
        #expect(system.isSystem)
        #expect(system.sender == nil)
        #expect(system.ref == ChatRef(type: "MEMBER", id: "u-maya"))
        #expect(page.nextCursor == "abc")
    }

    @Test func aMessageKindFromANewerServerStillDecodes() throws {
        let message = try decode(ChatMessage.self, """
        {"id": "m-9", "type": "POLL", "sender": {"id": "u-ben", "isFormerMember": false}, "createdAt": "2026-12-16T18:00:00Z"}
        """)

        #expect(message.type.rawValue == "POLL")
    }

    @Test func theDescriptionNeverContainsTheSignedImageURL() throws {
        let message = try decode(ChatMessage.self, """
        {"id": "m-2", "type": "IMAGE", "sender": {"id": "u-ben", "isFormerMember": false},
         "imageUrl": "https://s3.example.com/chat/m-2?X-Amz-Signature=secret", "createdAt": "2026-12-16T18:00:00Z"}
        """)

        #expect(!String(describing: message).contains("secret"))
        #expect(!String(reflecting: message).contains("secret"))
    }

    @Test func sendBodiesLeaveOutWhatTheyDontHave() throws {
        #expect(try encode(SendMessageBody.text("Hi", clientMsgId: "c-1"))
                == #"{"body":"Hi","clientMsgId":"c-1","type":"TEXT"}"#)
        #expect(try encode(SendMessageBody.image(mediaId: "md-1", clientMsgId: "c-2"))
                == #"{"clientMsgId":"c-2","mediaId":"md-1","type":"IMAGE"}"#)
        #expect(try encode(MarkReadBody(lastReadMessageId: "m-1")) == #"{"lastReadMessageId":"m-1"}"#)
        #expect(try encode(TypingBody()) == "{}")
    }

    @Test func endpointsMatchTheContract() {
        let page = ChatEndpoints.messages(planId: "p-1", page: PageRequest(cursor: "c", limit: 50))
        #expect(page.method == .get)
        #expect(page.path == "/plans/p-1/messages")
        #expect(page.query == [URLQueryItem(name: "cursor", value: "c"), URLQueryItem(name: "limit", value: "50")])

        let send = ChatEndpoints.send(planId: "p-1", .text("Hi", clientMsgId: "c-1"))
        #expect(send.method == .post)
        #expect(send.path == "/plans/p-1/messages")

        let read = ChatEndpoints.markRead(planId: "p-1", messageId: "m-1")
        #expect(read.method == .post)
        #expect(read.path == "/plans/p-1/messages/read")
    }

    @Test func topicsUseTheLowerCasePlanId() {
        #expect(PlanTopics.messages(planId: "0193ABCD-0000") == "/topic/plans/0193abcd-0000/messages")
        #expect(PlanTopics.activity(planId: "0193ABCD-0000") == "/topic/plans/0193abcd-0000/activity")
        #expect(PlanTopics.sendMessage(planId: "0193ABCD-0000") == "/app/plans/0193abcd-0000/messages")
        #expect(PlanTopics.typing(planId: "0193ABCD-0000") == "/app/plans/0193abcd-0000/typing")
    }

    @Test func decodesActivitySignals() {
        let typing = PlanActivity.decode(Data(#"{"type":"TYPING","actor":{"id":"u-ben","isFormerMember":false}}"#.utf8))
        #expect(typing == PlanActivity(type: .typing, actor: UserSummary(id: "u-ben")))

        let event = PlanActivity.decode(Data(#"{"type":"EVENT_CHANGED","entityId":"e-1","actor":{"id":"u-ben","isFormerMember":false}}"#.utf8))
        #expect(event?.type == .eventChanged)
        #expect(event?.entityId == "e-1")

        #expect(PlanActivity.decode(Data("not json".utf8)) == nil)
        #expect(PlanActivity.decode(Data(#"{"type":"SOMETHING_NEW"}"#.utf8))?.type.rawValue == "SOMETHING_NEW")
    }
}
