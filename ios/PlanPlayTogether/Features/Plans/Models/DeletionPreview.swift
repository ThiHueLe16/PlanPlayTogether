/// `GET /plans/{planId}/deletion-preview`: what deleting the plan takes with it (contract §6).
struct DeletionPreview: Decodable, Hashable, Sendable {
    let eventCount: Int
    let photoCount: Int
    let expenseCount: Int
    let messageCount: Int
    /// Shown, not blocking: every open pairwise balance once, debtor → creditor.
    let openBalances: [OpenBalance]
}
