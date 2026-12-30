/// `POST /settlements/{id}/reject` (contract §8): why the money didn't arrive (1–500 characters).
struct RejectSettlementBody: Encodable, Hashable, Sendable {
    let reason: String
}
