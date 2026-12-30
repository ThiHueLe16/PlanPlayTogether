import Foundation
import Testing
@testable import PlanPlayTogether

struct MoneyFormatterTests {

    private let us = MoneyFormatter(locale: Locale(identifier: "en_US"))
    private let de = MoneyFormatter(locale: Locale(identifier: "de_DE"))

    /// Formatters use (narrow) no-break spaces and a real minus sign; compare on plain characters.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{2212}", with: "-")
    }

    @Test func usesTheCurrencyExponent() {
        #expect(plain(us.string(from: Money(amountMinor: 1250, currency: "EUR"))) == "€12.50")
        #expect(plain(us.string(from: Money(amountMinor: 3000, currency: "JPY"))) == "¥3,000")
        #expect(plain(us.string(from: Money(amountMinor: 1234, currency: "KWD"))).hasSuffix("1.234"))
        #expect(plain(us.string(from: Money(amountMinor: 5, currency: "EUR"))) == "€0.05")
    }

    @Test func followsTheLocale() {
        #expect(plain(de.string(from: Money(amountMinor: 123456, currency: "EUR"))) == "1.234,56 €")
    }

    @Test func signDisplay() {
        let owe = Money(amountMinor: -1250, currency: "EUR")
        #expect(plain(us.string(from: owe)) == "-€12.50")
        #expect(plain(us.string(from: owe, sign: .never)) == "€12.50")
        #expect(plain(us.string(from: Money(amountMinor: 1250, currency: "EUR"), sign: .always)) == "+€12.50")
        #expect(plain(us.string(from: .zero("EUR"), sign: .always)) == "€0.00")
    }

    @Test func largeAmountsStayExact() {
        // 2^53 + 1 cannot be represented by a Double; Decimal keeps every digit.
        #expect(plain(us.string(from: Money(amountMinor: 9_007_199_254_740_993, currency: "JPY")))
            == "¥9,007,199,254,740,993")
    }

    @Test func unknownCurrencyShowsRawMinorUnits() {
        #expect(us.string(from: Money(amountMinor: 1250, currency: "XXX")) == "1250 XXX")
    }
}
