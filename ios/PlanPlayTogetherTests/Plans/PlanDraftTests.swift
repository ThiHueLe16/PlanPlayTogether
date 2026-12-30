import Testing
@testable import PlanPlayTogether

/// Mirrors the backend `PlanFieldRules`.
struct PlanDraftTests {
    private func draft(_ start: String = "2026-12-12", _ end: String = "2026-12-14") -> PlanDraft {
        var draft = PlanDraft(startDate: CalendarDate(start)!, endDate: CalendarDate(end)!, currency: "EUR")
        draft.title = "Lisbon"
        return draft
    }

    @Test func aValidDraftBecomesATrimmedBodyWithoutBlankFields() throws {
        var draft = draft()
        draft.title = "  Lisbon long weekend "
        draft.destination = "   "
        draft.description = " Pastéis\nand trams \n"

        let body = try #require(draft.body(coverMediaId: "m-1"))
        #expect(body.title == "Lisbon long weekend")
        #expect(body.destination == nil)
        #expect(body.description == "Pastéis\nand trams")
        #expect(body.coverMediaId == "m-1")
    }

    @Test func titleIsRequiredAndAtMost100CodePoints() {
        var draft = draft()
        draft.title = "  "
        #expect(draft.problems[.title] != nil)
        draft.title = String(repeating: "é", count: 100)
        #expect(draft.problems[.title] == nil)
        draft.title = String(repeating: "é", count: 101)
        #expect(draft.problems[.title] != nil)
        #expect(draft.body() == nil)
    }

    @Test func destinationIsOneShortLine() {
        var draft = draft()
        draft.destination = "Lisbon\nPortugal"
        #expect(draft.problems[.destination] != nil)
        draft.destination = String(repeating: "a", count: 121)
        #expect(draft.problems[.destination] != nil)
    }

    @Test func descriptionIsAtMost2000CodePoints() {
        var draft = draft()
        draft.description = String(repeating: "a", count: 2001)
        #expect(draft.problems[.description] != nil)
    }

    @Test func datesMustBeInOrderAndSpanAtMost366Days() {
        #expect(draft("2026-12-14", "2026-12-12").problems[.endDate] != nil)
        #expect(draft("2026-12-12", "2026-12-12").problems.isEmpty)
        #expect(draft("2026-01-01", "2027-01-01").problems.isEmpty) // 365 days later = 366 days in all
        #expect(draft("2026-01-01", "2027-01-02").problems[.endDate] != nil)
    }

    @Test func currencyMustBeOnTheAllowlist() {
        var draft = draft()
        draft.currency = "XXX"
        #expect(draft.problems[.currency] != nil)
        draft.currency = "eur"
        #expect(draft.problems[.currency] != nil)
    }
}
