/// What a SYSTEM message is about: `{"type": "EVENT"|"EXPENSE"|"SETTLEMENT"|"MEMBER", "id"}` (contract §9).
struct ChatRef: Decodable, Hashable, Sendable {
    /// `EVENT`, `EXPENSE`, `SETTLEMENT` or `MEMBER` (`id` is then the user); kept as text so new kinds decode.
    let type: String
    let id: String
}
