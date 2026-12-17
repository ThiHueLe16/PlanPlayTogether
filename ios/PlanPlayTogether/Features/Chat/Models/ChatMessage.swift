import Foundation

/// One message of a plan's chat (contract §9), from REST pages and the messages topic alike.
struct ChatMessage: Decodable, Hashable, Sendable, Identifiable, CustomStringConvertible, CustomDebugStringConvertible {
    let id: String
    /// Set by the sender's app; matches a message I sent to its echo.
    let clientMsgId: String?
    let type: ChatMessageType
    /// Missing for SYSTEM messages.
    let sender: UserSummary?
    /// The text, or an image's caption.
    let body: String?
    /// A short-lived signed URL: show it, never store or log it.
    let imageUrl: URL?
    let ref: ChatRef?
    let createdAt: Date

    init(
        id: String, clientMsgId: String? = nil, type: ChatMessageType, sender: UserSummary? = nil,
        body: String? = nil, imageUrl: URL? = nil, ref: ChatRef? = nil, createdAt: Date
    ) {
        self.id = id
        self.clientMsgId = clientMsgId
        self.type = type
        self.sender = sender
        self.body = body
        self.imageUrl = imageUrl
        self.ref = ref
        self.createdAt = createdAt
    }

    var isSystem: Bool { type == .system || sender == nil }

    /// Whether `clientMsgId` (lower-case, as the app makes them) is this message's.
    func answers(clientMsgId other: String) -> Bool {
        clientMsgId?.lowercased() == other.lowercased()
    }

    /// The order of the chat: by time, then by id (the server's cursor order).
    func isBefore(_ other: ChatMessage) -> Bool {
        createdAt != other.createdAt ? createdAt < other.createdAt : id < other.id
    }

    var description: String {
        "ChatMessage(id: \(id), type: \(type.rawValue), createdAt: \(createdAt)\(imageUrl == nil ? "" : ", <image url redacted>"))"
    }

    var debugDescription: String { description }
}
