/// What the event form is for.
enum EventFormMode: Hashable, Sendable {
    /// A new event, on `dayDate` or (`nil`) in Ideas.
    case create(dayDate: CalendarDate?)
    case edit(EventDetail)
}
