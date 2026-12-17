/// `POST /plans/{planId}/messages/read`: the newest message I've seen (contract §9).
struct MarkReadBody: Encodable, Hashable, Sendable {
    let lastReadMessageId: String
}
