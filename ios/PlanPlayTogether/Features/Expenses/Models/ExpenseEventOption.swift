/// An event an expense can belong to, read from the plan's itinerary.
struct ExpenseEventOption: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    let title: String
    /// `nil` for an idea not on a day yet.
    let dayDate: CalendarDate?
}
