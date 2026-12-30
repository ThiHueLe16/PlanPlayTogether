/// Screens pushed from the expenses list.
enum ExpenseRoute: Hashable, Sendable {
    case expense(id: String)
    case balances
    /// The plan's total and who paid what.
    case spending
}
