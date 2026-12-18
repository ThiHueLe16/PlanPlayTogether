import Foundation
import Testing
@testable import PlanPlayTogether

struct SettlementDraftTests {
    private let en = SettlementTestData.en
    private let eurOwed = Money(amountMinor: 1_450, currency: "EUR")

    private func ready(_ owed: Money, amount: String? = nil) -> SettlementDraft {
        var draft = SettlementDraft(owed: owed)
        if let amount { draft.amountText = amount }
        draft.proofMediaId = "md-1"
        return draft
    }

    @Test func startsAtTheWholeDebtInTheCurrencysDecimals() {
        #expect(SettlementDraft(owed: Money(amountMinor: -1_450, currency: "EUR")).amountText == "14.5")
        #expect(SettlementDraft(owed: Money(amountMinor: 3_000, currency: "JPY")).amountText == "3000")
        #expect(SettlementDraft(owed: Money(amountMinor: 1_234, currency: "KWD")).amountText == "1.234")
    }

    @Test func theWholeDebtIsAValidPayment() throws {
        let body = try #require(ready(eurOwed).body(toUserId: "u-m", owed: eurOwed, locale: en))

        #expect(body.amount == eurOwed)
        #expect(body.toUserId == "u-m")
        #expect(body.proofMediaId == "md-1")
        #expect(body.note == nil)
    }

    @Test func partOfTheDebtIsFine() throws {
        let body = try #require(ready(eurOwed, amount: "10").body(toUserId: "u-m", owed: eurOwed, locale: en))

        #expect(body.amount.amountMinor == 1_000)
    }

    @Test func aGermanCommaIsADecimalSeparator() throws {
        let body = try #require(ready(eurOwed, amount: "14,50").body(toUserId: "u-m", owed: eurOwed, locale: SettlementTestData.de))

        #expect(body.amount.amountMinor == 1_450)
    }

    @Test func neverMoreThanWhatIOwe() {
        let problems = ready(eurOwed, amount: "14.51").problems(owed: eurOwed, locale: en)

        #expect(problems[.amount]?.contains("14.50") == true)
        #expect(ready(eurOwed, amount: "14.51").body(toUserId: "u-m", owed: eurOwed, locale: en) == nil)
    }

    @Test func nothingWhenIOweNothing() {
        let zero = Money.zero("EUR")

        #expect(ready(zero, amount: "1").problems(owed: zero, locale: en)[.amount] != nil)
    }

    @Test func zeroAndUnreadableAmountsAreRefused() {
        #expect(ready(eurOwed, amount: "0").problems(owed: eurOwed, locale: en)[.amount] != nil)
        #expect(ready(eurOwed, amount: "").problems(owed: eurOwed, locale: en)[.amount] == "Enter the amount.")
        #expect(ready(eurOwed, amount: "abc").problems(owed: eurOwed, locale: en)[.amount] != nil)
        #expect(ready(eurOwed, amount: "-5").problems(owed: eurOwed, locale: en)[.amount] != nil)
    }

    @Test func respectsTheCurrencysDecimals() {
        let yen = Money(amountMinor: 3_000, currency: "JPY")
        let dinar = Money(amountMinor: 5_000, currency: "KWD")

        #expect(ready(yen, amount: "10.5").problems(owed: yen, locale: en)[.amount] == "JPY has no decimals.")
        #expect(ready(eurOwed, amount: "1.234").problems(owed: eurOwed, locale: en)[.amount] == "At most 2 decimals in EUR.")
        #expect(ready(dinar, amount: "1.234").problems(owed: dinar, locale: en).isEmpty)
        #expect(ready(dinar, amount: "1.234").body(toUserId: "u", owed: dinar, locale: en)?.amount.amountMinor == 1_234)
    }

    @Test func aProofIsRequired() {
        var draft = SettlementDraft(owed: eurOwed)
        draft.proofMediaId = nil

        #expect(draft.problems(owed: eurOwed, locale: en)[.proof] != nil)
        #expect(draft.body(toUserId: "u-m", owed: eurOwed, locale: en) == nil)
    }

    @Test func theNoteIsTrimmedAndBlankMeansNone() throws {
        var draft = ready(eurOwed)
        draft.note = "  \n "
        #expect(try #require(draft.body(toUserId: "u", owed: eurOwed, locale: en)).note == nil)

        draft.note = "  Dinner\nand taxi  "
        #expect(try #require(draft.body(toUserId: "u", owed: eurOwed, locale: en)).note == "Dinner\nand taxi")
    }

    @Test func theNoteHasAtMost500Characters() {
        var draft = ready(eurOwed)
        draft.note = String(repeating: "a", count: 500)
        #expect(draft.problems(owed: eurOwed, locale: en)[.note] == nil)

        draft.note = String(repeating: "a", count: 501)
        #expect(draft.problems(owed: eurOwed, locale: en)[.note] != nil)
    }

    @Test func serverFieldsMapToFormFields() {
        #expect(SettlementField(serverField: "amount.amountMinor") == .amount)
        #expect(SettlementField(serverField: "amount.currency") == .amount)
        #expect(SettlementField(serverField: "proofMediaId") == .proof)
        #expect(SettlementField(serverField: "note") == .note)
        #expect(SettlementField(serverField: "toUserId") == nil)
    }
}
