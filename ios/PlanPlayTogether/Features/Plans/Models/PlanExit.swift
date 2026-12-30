import Foundation

/// How I came to leave a plan's screens for good.
enum PlanExit: Hashable, Sendable {
    /// I left; the others carry on.
    case left
    /// I deleted it, or left as its last member (which deletes it): restorable until `purgeAfter` (30 days).
    case deleted(title: String, purgeAfter: Date?)
}
