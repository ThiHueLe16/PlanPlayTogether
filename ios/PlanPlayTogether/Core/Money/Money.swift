import Foundation

/// An amount of money: integer minor units plus an ISO-4217 code (contract §1). Never a floating-point value.
/// `amountMinor` may be negative for signed balances (+ owed to me, − I owe).
struct Money: Codable, Sendable, Hashable {
    let amountMinor: Int64
    let currency: String

    init(amountMinor: Int64, currency: String) {
        self.amountMinor = amountMinor
        self.currency = currency
    }

    static func zero(_ currency: String) -> Money {
        Money(amountMinor: 0, currency: currency)
    }

    var isZero: Bool { amountMinor == 0 }
    var isPositive: Bool { amountMinor > 0 }
    var isNegative: Bool { amountMinor < 0 }

    /// The same amount without its sign, e.g. to show "you owe €12.50" for −1250.
    var magnitude: Money {
        Money(amountMinor: amountMinor == .min ? .max : abs(amountMinor), currency: currency)
    }

    /// The amount in major units as an exact `Decimal` (1250 EUR → 12.50); `nil` for a currency off the allowlist.
    var decimalAmount: Decimal? {
        guard let exponent = CurrencyMinorUnits.exponent(of: currency) else { return nil }
        let value = Decimal(sign: .plus, exponent: -exponent, significand: Decimal(amountMinor.magnitude))
        return amountMinor < 0 ? -value : value
    }
}
