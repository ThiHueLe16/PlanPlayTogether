/// An open pairwise balance in a deletion preview: `from` owes `to` a positive `amount` in the plan currency.
struct OpenBalance: Decodable, Hashable, Sendable, Identifiable {
    let from: UserSummary
    let to: UserSummary
    let amount: Money

    var id: String { "\(from.id)>\(to.id)" }
}
