/// One participant in a create/update body: just the id (EQUAL), with `amountMinor` (EXACT, plan currency) or
/// with `shares` (SHARES).
struct ExpenseParticipantBody: Encodable, Hashable, Sendable {
    let userId: String
    let amountMinor: Int64?
    let shares: Int?

    init(userId: String, amountMinor: Int64? = nil, shares: Int? = nil) {
        self.userId = userId
        self.amountMinor = amountMinor
        self.shares = shares
    }
}
