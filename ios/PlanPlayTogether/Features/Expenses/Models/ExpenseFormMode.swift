/// What the expense form is for.
enum ExpenseFormMode: Hashable, Sendable {
    /// A new expense, optionally for an event.
    case create(eventId: String?)
    case edit(ExpenseDetail)
}
