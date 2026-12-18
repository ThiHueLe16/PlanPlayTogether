import Foundation

/// The exchange rate stored with an expense (contract §2): converted once on save and never re-read.
struct FxSnapshot: Codable, Hashable, Sendable {
    let rate: ExchangeRate
    let source: FxRateSource
    /// The provider's timestamp; required for `suggested`, optional for `manual`.
    let asOf: Date?

    init(rate: ExchangeRate, source: FxRateSource, asOf: Date? = nil) {
        self.rate = rate
        self.source = source
        self.asOf = asOf
    }
}
