/// One plan day and its events, sorted by start time (untimed last).
struct ItineraryDay: Decodable, Hashable, Sendable, Identifiable {
    let date: CalendarDate
    let events: [EventSummary]

    var id: CalendarDate { date }
}
