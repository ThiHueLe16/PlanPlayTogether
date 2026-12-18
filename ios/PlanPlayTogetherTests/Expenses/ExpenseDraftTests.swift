import Foundation
import Testing
@testable import PlanPlayTogether

struct ExpenseDraftTests {
    private let en = ExpenseTestData.en

    @Test func aGoodDraftBecomesTheBodyWithParticipantsInCanonicalOrder() throws {
        var draft = ExpenseTestData.draft()
        draft.participants = [ExpenseTestData.maya, ExpenseTestData.anna]

        let body = try #require(draft.body(planCurrency: "EUR", locale: en))

        #expect(body.title == "Taxi")
        #expect(body.original == Money(amountMinor: 3_000, currency: "EUR"))
        #expect(body.fx == nil)
        #expect(body.paidBy == ExpenseTestData.anna)
        #expect(body.participants == [
            ExpenseParticipantBody(userId: ExpenseTestData.anna), ExpenseParticipantBody(userId: ExpenseTestData.maya),
        ])
        #expect(body.version == nil)
    }

    @Test func aConversionTooLargeToStoreSaysSo() {
        var draft = ExpenseTestData.draft()
        draft.currency = "JPY"
        draft.amountText = "100000000"
        draft.rateText = "9999999999"

        let problems = draft.problems(planCurrency: "EUR", locale: en)

        #expect(problems[.amount] == "This amount is too large.")
        #expect(problems[.rate] == nil)
    }

    @Test func theTitleIsRequiredOnOneLineAndShort() {
        var draft = ExpenseTestData.draft()
        draft.title = "   "
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.title] != nil)
        draft.title = "Taxi\nback"
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.title] == "Use one line.")
        draft.title = String(repeating: "x", count: 121)
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.title] != nil)
        draft.title = String(repeating: "x", count: 120)
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.title] == nil)
    }

    @Test func amountsFollowTheCurrencysDecimals() {
        var draft = ExpenseTestData.draft()
        draft.amountText = "12,50"
        #expect(draft.original(locale: ExpenseTestData.de) == Money(amountMinor: 1_250, currency: "EUR"))
        draft.amountText = "0"
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.amount] == "The amount must be more than 0.")
        draft.currency = "JPY"
        draft.amountText = "3000.5"
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.amount] == "JPY has no decimals.")
        draft.currency = "KWD"
        draft.amountText = "1.2345"
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.amount] == "At most 3 decimals in KWD.")
        draft.amountText = "10000000000.01"
        #expect(draft.problems(planCurrency: "KWD", locale: en)[.amount] == "This amount is too large.")
    }

    @Test func anotherCurrencyNeedsARateAndIsConverted() {
        var draft = ExpenseTestData.draft()
        draft.currency = "JPY"
        draft.amountText = "3000"
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.rate] == "Enter the exchange rate.")

        draft.rateText = "0,0062"
        #expect(draft.problems(planCurrency: "EUR", locale: en).isEmpty)
        #expect(draft.convertedTotal(planCurrency: "EUR", locale: en) == Money(amountMinor: 1_860, currency: "EUR"))
        #expect(draft.fx(planCurrency: "EUR") == FxSnapshot(rate: try! ExchangeRate(string: "0.0062"), source: .manual))

        draft.rateText = "0.000000001"
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.rate] == "At most 8 decimals.")
        draft.rateText = "0.00000001"
        draft.amountText = "1"
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.rate]?.contains("smallest unit") == true)
    }

    @Test func aSuggestedRateIsSentAsSuchUntilChanged() {
        var draft = ExpenseTestData.draft()
        draft.currency = "JPY"
        draft.amountText = "3000"
        let suggested = FxSnapshot(rate: try! ExchangeRate(string: "0.0061"), source: .suggested, asOf: ExpenseFixtures.suggestion.asOf)
        draft.baseFx = suggested
        draft.rateText = "0.00610000"

        #expect(draft.fx(planCurrency: "EUR") == suggested)

        draft.rateText = "0.0063"
        #expect(draft.fx(planCurrency: "EUR")?.source == .manual)
        #expect(draft.fx(planCurrency: "EUR")?.asOf == nil)
    }

    @Test func aPayerAndAtLeastOneParticipantAreNeeded() {
        var draft = ExpenseTestData.draft()
        draft.paidBy = nil
        draft.participants = []

        let problems = draft.problems(planCurrency: "EUR", locale: en)

        #expect(problems[.paidBy] != nil)
        #expect(problems[.participants] != nil)
        #expect(draft.body(planCurrency: "EUR", locale: en) == nil)
    }

    @Test func exactAmountsMustAddUpToTheConvertedTotal() throws {
        var draft = ExpenseTestData.draft()
        draft.splitType = .exact
        draft.participants = [ExpenseTestData.anna, ExpenseTestData.ben]
        draft.exactTexts = [ExpenseTestData.anna: "20", ExpenseTestData.ben: ""]
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.split] == "Enter an amount for everyone (0 is fine).")

        draft.exactTexts[ExpenseTestData.ben] = "9.99"
        #expect(draft.problems(planCurrency: "EUR", locale: en)[.split] == "The amounts add up to €29.99, not €30.00.")

        draft.exactTexts[ExpenseTestData.ben] = "10"
        let body = try #require(draft.body(planCurrency: "EUR", locale: en))
        #expect(body.participants.map(\.amountMinor) == [2_000, 1_000])
        #expect(body.participants.allSatisfy { $0.shares == nil })
    }

    @Test func sharesAreSentAsWeights() throws {
        var draft = ExpenseTestData.draft()
        draft.splitType = .shares
        draft.shares[ExpenseTestData.ben] = 2

        let body = try #require(draft.body(planCurrency: "EUR", locale: en))

        #expect(body.participants.map(\.shares) == [1, 2, 1])
        #expect(draft.preview(planCurrency: "EUR", locale: en)
                == [ExpenseTestData.anna: 750, ExpenseTestData.ben: 1_500, ExpenseTestData.maya: 750])
    }

    @Test func anExpenseOpensAsItWasSaved() {
        let draft = ExpenseDraft(expense: ExpenseFixtures.ramenDetail)

        #expect(draft.title == "Ramen")
        #expect(draft.amountText == "3000")
        #expect(draft.currency == "JPY")
        #expect(draft.rateText == "0.0062")
        #expect(draft.baseFx == ExpenseFixtures.ramen.fx)
        #expect(draft.splitType == .exact)
        #expect(draft.exactTexts == [ExpenseTestData.ben: "9.3", ExpenseTestData.maya: "9.3"])
        #expect(draft.paidBy == ExpenseTestData.ben)
        // Unchanged, it is sent back with its own snapshot.
        #expect(draft.body(planCurrency: "EUR", locale: en, version: 1)?.fx == ExpenseFixtures.ramen.fx)
    }

    @Test func changedPartsCanBeTakenOverAnotherVersion() {
        let original = ExpenseDraft(expense: ExpenseFixtures.dinnerDetail)
        var mine = original
        mine.title = "Dinner (tip incl.)"
        mine.participants.remove(ExpenseTestData.maya)
        #expect(mine.changedParts(from: original) == [.title, .split])

        var theirs = original
        theirs.amountText = "100"
        theirs.eventId = nil
        for part in mine.changedParts(from: original) { theirs.take(part, from: mine) }

        #expect(theirs.title == "Dinner (tip incl.)")
        #expect(theirs.participants == [ExpenseTestData.anna, ExpenseTestData.ben])
        #expect(theirs.amountText == "100")
        #expect(theirs.eventId == nil)
    }
}
