/// How long a new invite stays valid (contract: 1–720 hours).
enum InviteDuration: Int, CaseIterable, Hashable, Sendable, Identifiable {
    case oneDay = 24
    case threeDays = 72
    case oneWeek = 168
    case thirtyDays = 720

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .oneDay: String(localized: "1 day")
        case .threeDays: String(localized: "3 days")
        case .oneWeek: String(localized: "1 week")
        case .thirtyDays: String(localized: "30 days")
        }
    }
}
