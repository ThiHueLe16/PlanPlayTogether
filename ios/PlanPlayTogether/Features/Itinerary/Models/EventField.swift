import Foundation

/// A field of the event form that a problem can be about. Link problems are about one row of the form.
enum EventField: Hashable, Sendable {
    case title
    case dayDate
    case startTime
    case endTime
    case placeName
    case address
    case notes
    /// The links as a whole (e.g. too many).
    case links
    /// One link row of the form, by its row id.
    case link(UUID)
    case attendees

}
