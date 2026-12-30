/// `GET /plans/{planId}/spending` (contract §8, "Spending response"): everything the group spent, and each person's
/// part of it, what they paid so far and what is still open between people.
struct PlanSpending: Decodable, Hashable, Sendable {
    let currency: String
    /// What was paid for the plan's expenses (payments between friends are not spending).
    let total: Money
    /// Ordered by user id; every active member, plus former members who took part.
    let members: [PersonSpending]
}
