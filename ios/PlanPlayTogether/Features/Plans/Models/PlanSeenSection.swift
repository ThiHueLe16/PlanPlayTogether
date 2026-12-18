import Foundation

/// A section with a "seen" marker on the server (`PUT /plans/{id}/seen/{section}`); chat has its read marker.
enum PlanSeenSection: String, Sendable {
    case itinerary
    case expenses

    init?(_ route: PlanSectionRoute) {
        switch route {
        case .itinerary: self = .itinerary
        case .expenses: self = .expenses
        case .chat, .settings: return nil
        }
    }
}
