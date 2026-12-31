import Foundation

/// A row of the plan list (contract §6 `PlanSummary`).
struct PlanSummary: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    let title: String
    let destination: String?
    let startDate: CalendarDate
    let endDate: CalendarDate
    let currency: String
    /// Short-lived signed URL: show it, never store it.
    let coverUrl: URL?
    /// The first 4 members.
    let memberAvatars: [UserSummary]
    let memberCount: Int
    /// Per section; the row shows their sum.
    let unread: PlanUnread
    /// Signed, in the plan currency: + owed to me, − I owe.
    let myNetBalance: Money

    /// Where I stand only means something with someone else in the plan (guests count): alone, nothing is shown.
    var showsBalance: Bool { memberCount > 1 || !myNetBalance.isZero }
}
