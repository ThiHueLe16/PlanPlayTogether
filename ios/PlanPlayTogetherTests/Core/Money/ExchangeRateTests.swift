import Foundation
import Testing
@testable import PlanPlayTogether

struct ExchangeRateTests {

    @Test func decodesFromAStringAndKeepsEveryDigit() throws {
        let rate = try JSONDecoder().decode(ExchangeRate.self, from: Data(#""0.12345678""#.utf8))
        #expect(rate.value == Decimal(string: "0.12345678"))
        #expect(rate.string == "0.12345678")
        #expect(String(data: try JSONEncoder().encode(rate), encoding: .utf8) == #""0.12345678""#)
    }

    @Test func refusesJSONNumbersAndBadValues() {
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ExchangeRate.self, from: Data("0.5".utf8)) }
        #expect(throws: ExchangeRate.Failure.tooManyDecimals) { try ExchangeRate(string: "0.123456789") }
        #expect(throws: ExchangeRate.Failure.notPositive) { try ExchangeRate(string: "0") }
        #expect(throws: ExchangeRate.Failure.notADecimal) { try ExchangeRate(string: "1e-3") }
        #expect(throws: ExchangeRate.Failure.notADecimal) { try ExchangeRate(string: "-1") }
    }

    @Test func theWireFormatIsStrict() {
        for lenient in ["0,0062", " 0.5", ".5", "1."] {
            #expect(throws: ExchangeRate.Failure.notADecimal) { try ExchangeRate(string: lenient) }
        }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ExchangeRate.self, from: Data(#""0,5""#.utf8)) }
    }

    @Test func boundsMatchTheServersNumeric18x8() throws {
        #expect(try ExchangeRate(string: "0.00000001").string == "0.00000001")
        #expect(try ExchangeRate(string: "9999999999.99999999").string == "9999999999.99999999")
        #expect(throws: ExchangeRate.Failure.tooLarge) { try ExchangeRate(string: "10000000000") }
        #expect(throws: ExchangeRate.Failure.tooLarge) {
            try ExchangeRate(string: "123456789012345678901234567890123456789012")
        }
        #expect(throws: ExchangeRate.Failure.tooLarge) { try ExchangeRate(Decimal(string: "10000000000")!) }
    }

    @Test(arguments: [("0,0062", "0.0062"), (" 1.5 ", "1.5"), (".5", "0.5"), (",25", "0.25")])
    func acceptsWhatUsersType(input: String, expected: String) throws {
        #expect(try ExchangeRate(userInput: input).string == expected)
    }

    @Test func userInputStillRejectsGarbage() {
        #expect(throws: ExchangeRate.Failure.notADecimal) { try ExchangeRate(userInput: "1,000.5") }
        #expect(throws: ExchangeRate.Failure.notADecimal) { try ExchangeRate(userInput: "") }
    }
}
