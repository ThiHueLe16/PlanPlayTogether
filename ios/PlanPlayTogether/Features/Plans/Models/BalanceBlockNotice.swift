/// Shown when leaving or removing someone is refused because balances are still open.
struct BalanceBlockNotice: Hashable, Sendable {
    let title: String
    let message: String
    let blocks: [MemberBalanceBlock]
    /// The blocks are mine (I tried to leave); else another member's (the owner tried to remove them).
    let isAboutMe: Bool
}
