import Foundation

/// A plan as its screen shows it (contract §6 `PlanDetail` = `PlanSummary` + these fields).
struct PlanDetail: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    let title: String
    let destination: String?
    let description: String?
    let startDate: CalendarDate
    let endDate: CalendarDate
    let currency: String
    let coverUrl: URL?
    let memberAvatars: [UserSummary]
    let memberCount: Int
    /// Per section, for the badges on the plan screen.
    let unread: PlanUnread
    let myNetBalance: Money
    /// Every day from start to end.
    let days: [CalendarDate]
    let myRole: PlanRole
    let createdBy: UserSummary
    /// Optimistic-locking version, sent back with edits.
    let version: Int

    /// What the plan's sections (itinerary, chat, expenses) need.
    var context: PlanContext {
        PlanContext(
            planId: id, title: title, currency: currency, startDate: startDate, endDate: endDate, days: days,
            myRole: myRole)
    }

    /// The list row for this plan (after creating or joining it).
    var summary: PlanSummary {
        PlanSummary(
            id: id, title: title, destination: destination, startDate: startDate, endDate: endDate,
            currency: currency, coverUrl: coverUrl, memberAvatars: memberAvatars, memberCount: memberCount,
            unread: unread, myNetBalance: myNetBalance)
    }

    /// The same plan with other unread counts (a section was opened).
    func with(unread: PlanUnread) -> PlanDetail {
        PlanDetail(
            id: id, title: title, destination: destination, description: description, startDate: startDate,
            endDate: endDate, currency: currency, coverUrl: coverUrl, memberAvatars: memberAvatars,
            memberCount: memberCount, unread: unread, myNetBalance: myNetBalance, days: days, myRole: myRole,
            createdBy: createdBy, version: version)
    }
}
