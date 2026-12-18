/// My side of the plan's balances: overall, and with each other active member (contract §8).
struct MyBalance: Decodable, Hashable, Sendable {
    /// + owed to me overall, − I owe overall.
    let net: Money
    let totalOwedToMe: Money
    let totalIOwe: Money
    let members: [MemberBalance]
}
