/// `GET /plans/{planId}/balances/with/{userId}` (contract §8): where I stand with one person, and every expense and
/// confirmed payment behind it, newest first. `net` > 0 they owe me, < 0 I owe them; it is the sum of the effects.
struct PairwiseBalance: Decodable, Hashable, Sendable {
    let with: UserSummary
    let net: Money
    let items: [PairwiseItem]
}
