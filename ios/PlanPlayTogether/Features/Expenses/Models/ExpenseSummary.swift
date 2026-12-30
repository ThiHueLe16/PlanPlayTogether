import Foundation

/// An expense in the list (contract §8 `ExpenseSummary`). `amount` is in the plan currency, converted once when
/// saved; `original` is what was paid.
struct ExpenseSummary: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    let title: String
    let paidBy: UserSummary
    let amount: Money
    let original: Money
    let fx: FxSnapshot
    let eventId: String?
    /// Missing once the event is deleted.
    let eventTitle: String?
    let participantCount: Int
    /// My part; missing when I don't share this cost.
    let myShare: Money?
    let createdAt: Date
    let version: Int

    var isConverted: Bool { original.currency != amount.currency }
}
