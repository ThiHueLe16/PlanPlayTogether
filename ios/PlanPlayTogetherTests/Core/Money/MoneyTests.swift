import Foundation
import Testing
@testable import PlanPlayTogether

struct MoneyTests {

    @Test func decodesAndEncodesTheContractShape() throws {
        let money = try JSONDecoder().decode(Money.self, from: Data(#"{"amountMinor":1450,"currency":"EUR"}"#.utf8))
        #expect(money == Money(amountMinor: 1450, currency: "EUR"))
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(money)) as? [String: Any]
        #expect(json?["amountMinor"] as? Int == 1450)
        #expect(json?["currency"] as? String == "EUR")
    }

    @Test func decimalAmountRespectsTheExponent() {
        #expect(Money(amountMinor: 1250, currency: "EUR").decimalAmount == Decimal(string: "12.5"))
        #expect(Money(amountMinor: 3000, currency: "JPY").decimalAmount == 3000)
        #expect(Money(amountMinor: 1234, currency: "KWD").decimalAmount == Decimal(string: "1.234"))
        #expect(Money(amountMinor: -5, currency: "EUR").decimalAmount == Decimal(string: "-0.05"))
        #expect(Money(amountMinor: 100, currency: "XXX").decimalAmount == nil)
    }

    @Test func signHelpers() {
        #expect(Money(amountMinor: -1250, currency: "EUR").magnitude == Money(amountMinor: 1250, currency: "EUR"))
        #expect(Money(amountMinor: .min, currency: "EUR").magnitude.amountMinor == .max)
        #expect(Money.zero("JPY").isZero)
        #expect(Money(amountMinor: 1, currency: "EUR").isPositive)
        #expect(Money(amountMinor: -1, currency: "EUR").isNegative)
    }
}
