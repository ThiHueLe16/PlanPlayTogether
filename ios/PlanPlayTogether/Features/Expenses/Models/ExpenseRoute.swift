/// Screens pushed from the expenses list.
enum ExpenseRoute: Hashable, Sendable {
    case expense(id: String)
    case balances
}
