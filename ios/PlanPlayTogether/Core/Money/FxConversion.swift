import Foundation

/// Converts an amount into another currency exactly as the server does (contract §8):
/// `round_half_even(amountMinor × rate × 10^(targetExponent − originalExponent))`. For showing what an expense
/// will be worth before saving; the server's stored amount is the one that counts.
enum FxConversion {
    enum Failure: Error, Equatable {
        /// Rounds to 0 in the target currency.
        case tooSmall
        /// Doesn't fit in 64 bits of minor units.
        case tooLarge
        /// A currency without a known exponent, or an amount that isn't positive.
        case invalid
    }

    /// - Returns: the converted amount, or `nil` when it rounds to 0, doesn't fit, or a currency is unknown.
    static func convert(_ original: Money, rate: ExchangeRate, to currency: String) -> Money? {
        try? result(original, rate: rate, to: currency).get()
    }

    static func result(_ original: Money, rate: ExchangeRate, to currency: String) -> Result<Money, Failure> {
        guard let from = CurrencyMinorUnits.exponent(of: original.currency),
              let to = CurrencyMinorUnits.exponent(of: currency), original.amountMinor > 0 else { return .failure(.invalid) }
        var exact = Decimal(original.amountMinor) * rate.value
        exact = Decimal(sign: exact.sign, exponent: exact.exponent + (to - from), significand: exact.significand)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 0, .bankers)
        guard rounded > 0 else { return .failure(.tooSmall) }
        guard rounded <= Decimal(Int64.max), let minor = Int64(NSDecimalNumber(decimal: rounded).stringValue) else {
            return .failure(.tooLarge)
        }
        return .success(Money(amountMinor: minor, currency: currency))
    }
}
