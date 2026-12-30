import Foundation

/// `GET /fx/suggested-rate`: 1 `from` = `rate` `to`, already rounded to 8 decimals so it can be echoed unchanged.
struct SuggestedRate: Decodable, Hashable, Sendable {
    let from: String
    let to: String
    let rate: ExchangeRate
    /// The provider, e.g. "ECB".
    let source: String
    let asOf: Date
}
