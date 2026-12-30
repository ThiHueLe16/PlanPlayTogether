import Foundation

/// Parses an amount the user typed into minor units, exactly and strictly: ASCII digits with at most one decimal
/// separator (`.` or `,`), no more decimals than the currency allows (JPY none, EUR 2, KWD 3), no sign, no grouping.
/// Strict on purpose: a lenient locale parser would read "12,50" in an English locale as 1250.
///
/// Either separator is accepted as the decimal point, except the locale's *grouping* separator followed by exactly
/// three digits: "1,250" in en_US could mean 1250 or (for KWD) 1.250, so it is `ambiguousSeparator` instead of a guess.
/// Only leading and trailing whitespace is ignored. "12." means 12.
enum MoneyParser {

    enum Failure: Error, Equatable, Sendable {
        case empty
        case unsupportedCurrency
        case notANumber
        /// "1,250" where `,` is the locale's thousands separator: the user should type "1250" or "1.250".
        case ambiguousSeparator
        case tooManyDecimals(allowed: Int)
        case tooLarge
    }

    static func minorUnits(
        from text: String, currency: String, locale: Locale = .autoupdatingCurrent
    ) throws(Failure) -> Int64 {
        guard let exponent = CurrencyMinorUnits.exponent(of: currency) else { throw .unsupportedCurrency }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw .empty }

        let separators = trimmed.filter { $0 == "." || $0 == "," }
        guard separators.count <= 1 else { throw .notANumber }
        let parts = trimmed.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "." || $0 == "," })
        let whole = parts[0]
        let fraction = parts.count == 2 ? parts[1] : ""
        guard whole.allSatisfy(\.isASCIIDigit), fraction.allSatisfy(\.isASCIIDigit),
              !(whole.isEmpty && fraction.isEmpty) else { throw .notANumber }

        if let separator = separators.first.map(String.init),
           separator != (locale.decimalSeparator ?? "."),
           separator == locale.groupingSeparator,
           fraction.count == 3 {
            throw .ambiguousSeparator
        }
        guard fraction.count <= exponent else { throw .tooManyDecimals(allowed: exponent) }

        // Integer arithmetic only: whole × 10^exponent + fraction padded to `exponent` digits.
        let digits = (whole.isEmpty ? "0" : String(whole)) + fraction
            + String(repeating: "0", count: exponent - fraction.count)
        let significant = digits.drop { $0 == "0" }
        guard significant.count <= 19, let value = Int64(significant.isEmpty ? "0" : String(significant)) else {
            throw .tooLarge
        }
        return value
    }

    static func money(
        from text: String, currency: String, locale: Locale = .autoupdatingCurrent
    ) throws(Failure) -> Money {
        Money(amountMinor: try minorUnits(from: text, currency: currency, locale: locale), currency: currency)
    }
}

private extension Character {
    /// Exactly one scalar in 0-9: "1\u{0303}" (1 + combining tilde) and Arabic-Indic digits are not digits here.
    var isASCIIDigit: Bool {
        unicodeScalars.count == 1 && ("0"..."9").contains(unicodeScalars.first!)
    }
}
