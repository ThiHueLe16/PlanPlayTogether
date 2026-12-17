/// Body of `POST /plans/{planId}/events`. Optional fields that are `nil` are left out; `attendeeIds` left out
/// means everyone is going.
struct CreateEventBody: Encodable, Hashable, Sendable {
    let dayDate: CalendarDate?
    let startTime: ClockTime?
    let endTime: ClockTime?
    let title: String
    let placeName: String?
    let address: String?
    let notes: String?
    let links: [EventLink]?
    let attendeeIds: [String]?
}
