import Foundation

/// One way of listing my plans: a sort, a status filter, and the local day they are judged on. The server orders and
/// pages the list (contract §6, "Plan list order"); the same rules here only place a plan I just created or joined
/// without reloading.
struct PlanListOrder: Hashable, Sendable {
    var sort: PlanListSort
    var status: PlanStatusFilter
    /// My local calendar day: sent along, so the server compares days, never times.
    var today: CalendarDate

    var queryItems: [URLQueryItem] {
        [
            URLQueryItem(name: "sort", value: sort.rawValue),
            URLQueryItem(name: "status", value: status.rawValue),
            URLQueryItem(name: "today", value: today.description),
        ]
    }

    /// Whether the status filter keeps `plan`.
    func includes(_ plan: PlanSummary) -> Bool {
        switch status {
        case .all: true
        case .ongoing: plan.startDate <= today && today <= plan.endDate
        case .upcoming: plan.startDate > today
        case .past: plan.endDate < today
        }
    }

    /// Whether `lhs` comes before `rhs` (same keys as the server: group, dates, then id).
    func isOrdered(_ lhs: PlanSummary, before rhs: PlanSummary) -> Bool {
        let left = key(lhs)
        let right = key(rhs)
        if left.group != right.group { return left.group < right.group }
        if left.first != right.first { return left.first < right.first }
        if left.second != right.second { return left.second < right.second }
        return lhs.id < rhs.id
    }

    /// Ascending keys: day numbers, negated for "latest first".
    private func key(_ plan: PlanSummary) -> (group: Int, first: Int, second: Int) {
        let start = Self.epoch.days(until: plan.startDate)
        let end = Self.epoch.days(until: plan.endDate)
        switch sort {
        case .smart:
            return plan.endDate >= today ? (0, start, end) : (1, -end, -start)
        case .oldestFirst:
            return (0, start, end)
        case .newestFirst:
            return (0, -start, -end)
        }
    }

    private static let epoch = CalendarDate(year: 1970, month: 1, day: 1)!
}
