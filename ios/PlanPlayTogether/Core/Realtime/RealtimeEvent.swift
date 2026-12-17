import Foundation

/// What a subscription stream delivers.
enum RealtimeEvent: Hashable, Sendable {
    /// The subscription is (again) active on the server. Sent after every (re)connect: refetch over REST what
    /// may have been missed while it was not.
    case subscribed
    /// A MESSAGE body (JSON) for this destination.
    case message(Data)
}
