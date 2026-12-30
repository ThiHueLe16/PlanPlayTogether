import Testing
@testable import PlanPlayTogether

struct CurrencyMinorUnitsTests {

    @Test func exponentsMatchTheBackendAllowlist() {
        #expect(CurrencyMinorUnits.exponent(of: "EUR") == 2)
        #expect(CurrencyMinorUnits.exponent(of: "JPY") == 0)
        #expect(CurrencyMinorUnits.exponent(of: "KWD") == 3)
        #expect(CurrencyMinorUnits.exponent(of: "ISK") == 0)
        #expect(CurrencyMinorUnits.supportedCodes.count == 47)
    }

    /// The whole backend allowlist (`common/money/CurrencyMinorUnits.java`): an exponent must never change.
    @Test func everyExponentMatchesTheBackend() {
        let backend: [String: Int] = [
            "EUR": 2, "GBP": 2, "CHF": 2, "SEK": 2, "NOK": 2, "DKK": 2, "PLN": 2, "CZK": 2, "HUF": 2, "RON": 2,
            "BGN": 2, "ISK": 0, "TRY": 2,
            "USD": 2, "CAD": 2, "MXN": 2, "BRL": 2, "CLP": 0, "COP": 2, "ARS": 2, "PEN": 2,
            "JPY": 0, "KRW": 0, "VND": 0, "CNY": 2, "HKD": 2, "TWD": 2, "SGD": 2, "THB": 2, "MYR": 2, "IDR": 2,
            "PHP": 2, "INR": 2, "AUD": 2, "NZD": 2,
            "AED": 2, "SAR": 2, "QAR": 2, "ILS": 2, "EGP": 2, "ZAR": 2, "MAD": 2, "KWD": 3, "BHD": 3, "OMR": 3,
            "JOD": 3, "TND": 3,
        ]
        #expect(Set(CurrencyMinorUnits.supportedCodes) == Set(backend.keys))
        for (code, exponent) in backend {
            #expect(CurrencyMinorUnits.exponent(of: code) == exponent, "\(code)")
        }
    }

    @Test func unknownAndLowerCaseCodesAreNotSupported() {
        #expect(CurrencyMinorUnits.exponent(of: "XXX") == nil)
        #expect(CurrencyMinorUnits.exponent(of: "eur") == nil)
        #expect(!CurrencyMinorUnits.isSupported("BTC"))
    }
}
