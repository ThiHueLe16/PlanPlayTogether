import Foundation

/// A link on an event: a menu, tickets, a booking (contract §7).
struct EventLink: Codable, Hashable, Sendable {
    let label: String?
    let url: URL
}
