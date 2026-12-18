/// `GET /plans/{planId}/balances` (contract §8): strict pairwise, only confirmed payments count.
struct Balances: Decodable, Hashable, Sendable {
    let currency: String
    let me: MyBalance
    let groupPairs: [GroupPair]
}
