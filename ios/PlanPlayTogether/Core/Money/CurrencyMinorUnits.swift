import Foundation

/// The fixed currency allowlist with each currency's minor-unit exponent (JPY 0, EUR 2, KWD 3 …).
/// Mirrors the backend's `CurrencyMinorUnits` exactly (contract §1). Never derived from the system's currency data:
/// adding a currency is fine, changing an exponent never is.
enum CurrencyMinorUnits {

    static let exponents: [String: Int] = [
        // Europe
        "EUR": 2, "GBP": 2, "CHF": 2, "SEK": 2, "NOK": 2, "DKK": 2, "PLN": 2, "CZK": 2, "HUF": 2, "RON": 2,
        "BGN": 2, "ISK": 0, "TRY": 2,
        // Americas
        "USD": 2, "CAD": 2, "MXN": 2, "BRL": 2, "CLP": 0, "COP": 2, "ARS": 2, "PEN": 2,
        // Asia-Pacific
        "JPY": 0, "KRW": 0, "VND": 0, "CNY": 2, "HKD": 2, "TWD": 2, "SGD": 2, "THB": 2, "MYR": 2, "IDR": 2,
        "PHP": 2, "INR": 2, "AUD": 2, "NZD": 2,
        // Middle East & Africa
        "AED": 2, "SAR": 2, "QAR": 2, "ILS": 2, "EGP": 2, "ZAR": 2, "MAD": 2, "KWD": 3, "BHD": 3, "OMR": 3,
        "JOD": 3, "TND": 3,
    ]

    /// Codes in alphabetical order, e.g. for a currency picker.
    static let supportedCodes: [String] = exponents.keys.sorted()

    /// The exponent of an allowlisted currency; `nil` for anything else (including lower-case codes).
    static func exponent(of currency: String) -> Int? {
        exponents[currency]
    }

    static func isSupported(_ currency: String) -> Bool {
        exponents[currency] != nil
    }
}
