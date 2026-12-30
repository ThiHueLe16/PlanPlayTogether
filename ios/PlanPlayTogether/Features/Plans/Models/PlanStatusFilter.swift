/// Which plans the list keeps, by calendar day against my local today (contract §6; `GET /plans?status=`). Every
/// plan has dates, so there is no "undated" filter.
enum PlanStatusFilter: String, CaseIterable, Hashable, Sendable {
    case all = "ALL"
    /// Today is between its first and last day (both included).
    case ongoing = "ONGOING"
    /// Starts after today.
    case upcoming = "UPCOMING"
    /// Ended before today.
    case past = "PAST"

    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .ongoing: String(localized: "Ongoing")
        case .upcoming: String(localized: "Upcoming")
        case .past: String(localized: "Past")
        }
    }

    /// When the filter keeps no plan.
    var emptyMessage: String {
        switch self {
        case .all: String(localized: "No plans yet")
        case .ongoing: String(localized: "No plan is happening right now")
        case .upcoming: String(localized: "No upcoming plans yet")
        case .past: String(localized: "No past plans yet")
        }
    }
}
