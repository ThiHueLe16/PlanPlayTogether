/// Why someone can't leave or be removed yet (`409 MEMBER_HAS_OPEN_BALANCE`, `details.balances`): an open balance
/// with `with`, or a settlement with them still waiting for confirmation (then `net` may be zero).
struct MemberBalanceBlock: Decodable, Hashable, Sendable, Identifiable {
    let with: UserSummary
    /// Signed, from the leaving member's side: + owed to them, − they owe.
    let net: Money
    let pendingSettlementId: String?

    var id: String { with.id }

    /// The blocks in the error's details; empty when there are none or they can't be read.
    static func blocks(in error: APIError) -> [MemberBalanceBlock] {
        error.serverError?.details?["balances"]?.decoded(as: [MemberBalanceBlock].self) ?? []
    }
}
