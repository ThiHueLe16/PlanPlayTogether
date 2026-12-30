import Foundation
import Testing
@testable import PlanPlayTogether

struct FxConversionTests {
    private func rate(_ text: String) -> ExchangeRate { try! ExchangeRate(string: text) }

    @Test func convertsAcrossCurrencyExponents() {
        // ¥3000 × 0.0062 = €18.60
        #expect(FxConversion.convert(Money(amountMinor: 3_000, currency: "JPY"), rate: rate("0.0062"), to: "EUR")
                == Money(amountMinor: 1_860, currency: "EUR"))
        // €12.50 × 160.5 = ¥2006.25 → ¥2006
        #expect(FxConversion.convert(Money(amountMinor: 1_250, currency: "EUR"), rate: rate("160.5"), to: "JPY")
                == Money(amountMinor: 2_006, currency: "JPY"))
        // KWD 1.000 × 3 = €3.00
        #expect(FxConversion.convert(Money(amountMinor: 1_000, currency: "KWD"), rate: rate("3"), to: "EUR")
                == Money(amountMinor: 300, currency: "EUR"))
    }

    @Test func halvesRoundToEven() {
        // ¥3 × 0.005 = 1.5 cents → 2; ¥5 × 0.005 = 2.5 cents → 2
        #expect(FxConversion.convert(Money(amountMinor: 3, currency: "JPY"), rate: rate("0.005"), to: "EUR")?.amountMinor == 2)
        #expect(FxConversion.convert(Money(amountMinor: 5, currency: "JPY"), rate: rate("0.005"), to: "EUR")?.amountMinor == 2)
        #expect(FxConversion.convert(Money(amountMinor: 7, currency: "JPY"), rate: rate("0.005"), to: "EUR")?.amountMinor == 4)
    }

    @Test func whatRoundsToZeroOrDoesNotFitIsNothing() {
        #expect(FxConversion.convert(Money(amountMinor: 1, currency: "JPY"), rate: rate("0.005"), to: "EUR") == nil)
        #expect(FxConversion.convert(Money(amountMinor: 1_000_000_000_000, currency: "JPY"), rate: rate("9999999999"), to: "EUR") == nil)
        #expect(FxConversion.convert(Money(amountMinor: 100, currency: "XXX"), rate: rate("1"), to: "EUR") == nil)
        #expect(FxConversion.convert(Money(amountMinor: 0, currency: "JPY"), rate: rate("1"), to: "EUR") == nil)
    }
}
