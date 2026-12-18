/// One participant's part of an expense: their share in the plan currency (and their weight for SHARES).
struct ExpenseSplit: Decodable, Hashable, Sendable, Identifiable {
    let user: UserSummary
    let share: Money
    let sharesWeight: Int?

    var id: String { user.id }
}
