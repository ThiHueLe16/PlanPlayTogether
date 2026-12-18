/// A screen of another feature that a plan screen opens: an expense or event from a chat line, an event's
/// expenses from the event, where I stand with one member and the payments from the balances. Pushed onto the shared navigation path (`PlanNavigation`); the plan screen resolves it
/// through `PlanLinks`.
enum PlanLink: Hashable, Sendable {
    case expense(id: String)
    case event(id: String)
    case eventExpenses(eventId: String, eventTitle: String)
    /// My balance with one person, what makes it up, and settling up.
    case balanceWith(user: UserSummary)
    /// The plan's payments.
    case payments
}
