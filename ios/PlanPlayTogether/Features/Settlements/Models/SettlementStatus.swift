/// Where a payment stands (contract §8): `PENDING_CONFIRMATION → CONFIRMED | REJECTED | CANCELLED`. A struct so a
/// status added on the server later still decodes.
struct SettlementStatus: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let pendingConfirmation = SettlementStatus(rawValue: "PENDING_CONFIRMATION")
    static let confirmed = SettlementStatus(rawValue: "CONFIRMED")
    static let rejected = SettlementStatus(rawValue: "REJECTED")
    static let cancelled = SettlementStatus(rawValue: "CANCELLED")

    /// How a list shows it.
    var label: String {
        switch self {
        case .pendingConfirmation: String(localized: "Waiting for confirmation")
        case .confirmed: String(localized: "Confirmed")
        case .rejected: String(localized: "Rejected")
        case .cancelled: String(localized: "Cancelled")
        default: rawValue.capitalized
        }
    }
}
