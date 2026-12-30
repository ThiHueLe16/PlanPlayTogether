/// How an expense is shared among its participants (contract §8).
enum SplitType: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
    /// Equal parts; leftover cents go one each to the first participants by user id.
    case equal = "EQUAL"
    /// An amount per person (plan currency) that adds up to the total.
    case exact = "EXACT"
    /// Weights such as 2:1:1; leftover cents by largest remainder.
    case shares = "SHARES"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .equal: String(localized: "Equally")
        case .exact: String(localized: "Amounts")
        case .shares: String(localized: "Shares")
        }
    }
}
