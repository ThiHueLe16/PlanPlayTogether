/// `POST /plans/{planId}/expenses` and `PATCH /expenses/{id}` (contract §8). PATCH replaces the whole expense:
/// what is left out is cleared (no `eventId` = plan level, no `receiptMediaId` = receipt removed), and it carries
/// the `version` the edit started from.
struct ExpenseBody: Encodable, Hashable, Sendable {
    let title: String
    let eventId: String?
    let paidBy: String
    let original: Money
    /// Only when the expense is not in the plan currency.
    let fx: FxSnapshot?
    let splitType: SplitType
    let participants: [ExpenseParticipantBody]
    let receiptMediaId: String?
    /// Updates only.
    let version: Int?
}
