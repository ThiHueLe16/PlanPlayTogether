import Foundation

/// A photo on an event. `url` and `thumbUrl` are short-lived signed URLs: show them, never store them.
struct EventPhoto: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    let url: URL
    let thumbUrl: URL?
    let uploadedBy: UserSummary
    let createdAt: Date
}
