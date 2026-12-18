/// Where I stand with one other member (contract §8): `net` > 0 they owe me, < 0 I owe them.
struct MemberBalance: Decodable, Hashable, Sendable, Identifiable {
    let user: UserSummary
    let net: Money
    /// A payment between us waiting for confirmation.
    let pendingSettlementId: String?

    var id: String { user.id }
}
