/// `{"clientMsgId", "type": "TEXT"|"IMAGE", "body"?, "mediaId"?}` for STOMP and the REST fallback alike (contract
/// §9). Sent again with the same `clientMsgId`, the server answers with the original message.
struct SendMessageBody: Encodable, Hashable, Sendable {
    let clientMsgId: String
    let type: ChatMessageType
    let body: String?
    let mediaId: String?

    static func text(_ text: String, clientMsgId: String) -> SendMessageBody {
        SendMessageBody(clientMsgId: clientMsgId, type: .text, body: text, mediaId: nil)
    }

    static func image(mediaId: String, clientMsgId: String) -> SendMessageBody {
        SendMessageBody(clientMsgId: clientMsgId, type: .image, body: nil, mediaId: mediaId)
    }
}
