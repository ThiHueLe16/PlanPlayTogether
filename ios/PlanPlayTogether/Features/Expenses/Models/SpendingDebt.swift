/// One open debt in "who paid what": the other person (who is owed, or who owes) and how much.
struct SpendingDebt: Decodable, Hashable, Sendable, Identifiable {
    let person: UserSummary
    let amount: Money

    var id: String { person.id }
}
