/// A chat message's kind (contract §9). A struct so a kind added on the server later still decodes.
struct ChatMessageType: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let text = ChatMessageType(rawValue: "TEXT")
    static let image = ChatMessageType(rawValue: "IMAGE")
    /// Written by the server when something happened in the plan (no sender).
    static let system = ChatMessageType(rawValue: "SYSTEM")
}
