/// How the plan list is ordered by date (contract §6, "Plan list order"; `GET /plans?sort=`).
enum PlanListSort: String, CaseIterable, Hashable, Sendable {
    /// Ongoing and upcoming first (soonest first), then past ones (most recently ended first).
    case smart = "SMART"
    case oldestFirst = "OLDEST_FIRST"
    case newestFirst = "NEWEST_FIRST"

    var title: String {
        switch self {
        case .smart: String(localized: "Smart (by date)")
        case .oldestFirst: String(localized: "Oldest to newest")
        case .newestFirst: String(localized: "Newest to oldest")
        }
    }
}
