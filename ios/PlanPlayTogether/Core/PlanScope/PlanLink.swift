/// A screen of another feature that a plan screen opens: an expense or event from a chat line, an event's
/// expenses from the event. Pushed onto the shared navigation path (`PlanNavigation`); the plan screen resolves it
/// through `PlanLinks`.
enum PlanLink: Hashable, Sendable {
    case expense(id: String)
    case event(id: String)
    case eventExpenses(eventId: String, eventTitle: String)
}
