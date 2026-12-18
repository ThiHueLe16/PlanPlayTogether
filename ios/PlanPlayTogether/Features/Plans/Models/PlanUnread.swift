import Foundation

/// What I haven't seen in a plan, per section (contract §6 `unread`); each count capped at 100 by the server.
struct PlanUnread: Decodable, Hashable, Sendable {
    /// Messages from others since my read marker.
    var chat: Int
    /// Events others added, edited or removed since I last opened the itinerary.
    var itinerary: Int
    /// Expenses and payments others changed since I last opened the expenses.
    var expenses: Int

    static let zero = PlanUnread(chat: 0, itinerary: 0, expenses: 0)

    /// The plan list's one badge.
    var total: Int { chat + itinerary + expenses }

    /// Read on opening a section: its badge goes at once.
    func clearing(_ route: PlanSectionRoute) -> PlanUnread {
        var cleared = self
        switch route {
        case .chat: cleared.chat = 0
        case .itinerary: cleared.itinerary = 0
        case .expenses: cleared.expenses = 0
        case .settings: break
        }
        return cleared
    }
}
