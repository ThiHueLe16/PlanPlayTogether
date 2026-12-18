/// Where an expense's exchange rate came from (contract §2 `FxSnapshot`).
enum FxRateSource: String, Codable, Hashable, Sendable {
    /// The expense is in the plan currency: no rate needed.
    case none = "NONE"
    /// The provider's rate (`GET /fx/suggested-rate`), echoed unchanged with its `asOf`.
    case suggested = "SUGGESTED"
    /// Typed by the user.
    case manual = "MANUAL"
}
