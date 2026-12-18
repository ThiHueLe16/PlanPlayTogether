/// Who owes whom across the group (any two members, not only me).
struct GroupPair: Decodable, Hashable, Sendable, Identifiable {
    let from: UserSummary
    let to: UserSummary
    let amount: Money

    var id: String { "\(from.id)>\(to.id)" }
}
