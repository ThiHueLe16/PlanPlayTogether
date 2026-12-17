import Foundation
import Testing
@testable import PlanPlayTogether

struct MoneyParserTests {
    private static let english = Locale(identifier: "en_US")
    private static let german = Locale(identifier: "de_DE")

    @Test(arguments: [
        ("12.50", "EUR", Int64(1250)), ("12,50", "EUR", 1250), ("12.5", "EUR", 1250), ("12", "EUR", 1200),
        (".5", "EUR", 50), ("0,05", "EUR", 5), (" 1250 ", "EUR", 125_000), ("3000", "JPY", 3000),
        ("1.234", "KWD", 1234), ("0", "EUR", 0), ("007", "JPY", 7), ("12.", "EUR", 1200),
        ("0000000000000000000000012", "EUR", 1200),
    ])
    func parsesExactly(text: String, currency: String, expected: Int64) throws {
        #expect(try MoneyParser.minorUnits(from: text, currency: currency, locale: Self.english) == expected)
    }

    @Test func rejectsMoreDecimalsThanTheCurrencyHas() {
        #expect(throws: MoneyParser.Failure.tooManyDecimals(allowed: 2)) {
            try MoneyParser.minorUnits(from: "12.505", currency: "EUR", locale: Self.english)
        }
        #expect(throws: MoneyParser.Failure.tooManyDecimals(allowed: 0)) {
            try MoneyParser.minorUnits(from: "3000.5", currency: "JPY", locale: Self.english)
        }
    }

    @Test(arguments: ["1,234.56", "1.234,56", "12a", "-5", "+5", "€12", ".", "1..2", "1e3", "1 250", "1\u{0303}", "١٢"])
    func rejectsAnythingButDigitsAndOneSeparator(text: String) {
        #expect(throws: MoneyParser.Failure.notANumber) {
            try MoneyParser.minorUnits(from: text, currency: "EUR", locale: Self.english)
        }
    }

    @Test func aThousandsSeparatorBeforeThreeDigitsIsAmbiguous() throws {
        // en_US: "," groups thousands, so "1,250" KWD could be 1250 KWD or 1.250 KWD — never guess.
        #expect(throws: MoneyParser.Failure.ambiguousSeparator) {
            try MoneyParser.minorUnits(from: "1,250", currency: "KWD", locale: Self.english)
        }
        #expect(throws: MoneyParser.Failure.ambiguousSeparator) {
            try MoneyParser.minorUnits(from: "1.250", currency: "KWD", locale: Self.german)
        }
        // The locale's own decimal separator is never ambiguous.
        #expect(try MoneyParser.minorUnits(from: "1.250", currency: "KWD", locale: Self.english) == 1250)
        #expect(try MoneyParser.minorUnits(from: "1,250", currency: "KWD", locale: Self.german) == 1250)
        // Two decimals after a grouping character can only be decimals.
        #expect(try MoneyParser.minorUnits(from: "12.50", currency: "EUR", locale: Self.german) == 1250)
    }

    @Test func rejectsEmptyUnsupportedAndOverflowingInput() throws {
        #expect(throws: MoneyParser.Failure.empty) {
            try MoneyParser.minorUnits(from: "  ", currency: "EUR", locale: Self.english)
        }
        #expect(throws: MoneyParser.Failure.unsupportedCurrency) {
            try MoneyParser.minorUnits(from: "12", currency: "XXX", locale: Self.english)
        }
        #expect(throws: MoneyParser.Failure.tooLarge) {
            try MoneyParser.minorUnits(from: "92233720368547758.08", currency: "EUR", locale: Self.english)
        }
        #expect(try MoneyParser.minorUnits(from: "92233720368547758.07", currency: "EUR", locale: Self.english) == .max)
    }
}
