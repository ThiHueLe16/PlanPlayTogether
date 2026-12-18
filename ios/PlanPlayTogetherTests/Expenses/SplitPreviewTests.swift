import Testing
@testable import PlanPlayTogether

struct SplitPreviewTests {
    private func people(_ ids: [String], amounts: [Int64]? = nil, shares: [Int]? = nil) -> [ExpenseParticipantBody] {
        ids.enumerated().map { index, id in
            ExpenseParticipantBody(userId: id, amountMinor: amounts?[index], shares: shares?[index])
        }
    }

    @Test func equalGivesLeftoverCentsToTheFirstByCanonicalId() {
        // Given in any order and case; "a…" sorts first as lower-case text.
        let shares = SplitPreview.shares(total: 1_000, type: .equal, participants: people(["c-3", "B-2", "a-1"]))

        #expect(shares == ["a-1": 334, "B-2": 333, "c-3": 333])
    }

    @Test func sharesUseTheLargestRemainder() {
        #expect(SplitPreview.shares(total: 1_000, type: .shares, participants: people(["a", "b", "c"], shares: [2, 1, 1]))
                == ["a": 500, "b": 250, "c": 250])
        // 1001 × 2/5 = 400.4, × 3/5 = 600.6: the leftover cent goes to the larger remainder (b), not the first.
        #expect(SplitPreview.shares(total: 1_001, type: .shares, participants: people(["a", "b"], shares: [2, 3]))
                == ["a": 400, "b": 601])
        // Equal remainders: by canonical order.
        #expect(SplitPreview.shares(total: 100, type: .shares, participants: people(["c", "a", "b"], shares: [1, 1, 1]))
                == ["a": 34, "b": 33, "c": 33])
    }

    @Test func exactTakesTheAmountsAsGiven() {
        #expect(SplitPreview.shares(total: 1_000, type: .exact, participants: people(["a", "b"], amounts: [600, 0]))
                == ["a": 600, "b": 0])
    }

    @Test func whatCantBeWorkedOutIsNothing() {
        #expect(SplitPreview.shares(total: 1_000, type: .equal, participants: []) == nil)
        #expect(SplitPreview.shares(total: 0, type: .equal, participants: people(["a"])) == nil)
        #expect(SplitPreview.shares(total: 1_000, type: .exact, participants: people(["a", "b"], amounts: nil)) == nil)
        #expect(SplitPreview.shares(total: 1_000, type: .shares, participants: people(["a"], shares: [0])) == nil)
        #expect(SplitPreview.shares(total: .max, type: .shares, participants: people(["a", "b"], shares: [10_000, 1])) == nil)
    }

    @Test func sharesAlwaysAddUpToTheTotal() {
        for total: Int64 in [1, 7, 99, 1_001, 123_457] {
            let equal = SplitPreview.shares(total: total, type: .equal, participants: people(["a", "b", "c", "d", "e", "f", "g"]))
            let weighted = SplitPreview.shares(
                total: total, type: .shares, participants: people(["a", "b", "c"], shares: [3, 7, 11]))
            #expect(equal?.values.reduce(0, +) == total)
            #expect(weighted?.values.reduce(0, +) == total)
        }
    }
}
