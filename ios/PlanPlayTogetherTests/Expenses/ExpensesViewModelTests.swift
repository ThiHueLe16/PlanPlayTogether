import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct ExpensesViewModelTests {
    private let topic = PlanTopics.activity(planId: ExpenseFixtures.context.planId)

    @Test func loadsTheFirstPageAndTheBalances() async {
        let repository = MockExpensesRepository()
        let viewModel = ExpensesViewModel(context: ExpenseFixtures.context, repository: repository)

        await viewModel.load()

        #expect(viewModel.expenses.value == [ExpenseFixtures.dinner, ExpenseFixtures.ramen])
        #expect(viewModel.balances.value == ExpenseFixtures.balances)
        #expect(repository.calls.pages == [PageRequest(limit: 30)])
        #expect(!viewModel.hasMore)
    }

    @Test func thePlanListAlsoLoadsTheTotalButOneEventsListDoesNot() async {
        let repository = MockExpensesRepository()
        let planList = ExpensesViewModel(context: ExpenseFixtures.context, repository: repository)
        await planList.load()
        #expect(planList.spending.value == ExpenseFixtures.spending)

        let eventList = ExpensesViewModel(context: ExpenseFixtures.context, eventId: "ev-dinner", repository: repository)
        await eventList.load()
        #expect(repository.calls.spendingLoads == 1)
        #expect(eventList.spending.value == nil)
    }

    @Test func aFailedTotalLeavesTheListAndBalancesShown() async {
        let repository = MockExpensesRepository(onSpending: { () throws(APIError) in throw .transport(.timedOut) })
        let viewModel = ExpensesViewModel(context: ExpenseFixtures.context, repository: repository)

        await viewModel.load()

        #expect(viewModel.expenses.value != nil)
        #expect(viewModel.balances.value == ExpenseFixtures.balances)
        guard case .failed(let problem) = viewModel.spending else {
            Issue.record("expected the total to fail, got \(viewModel.spending)")
            return
        }
        #expect(problem.canRetry)
    }

    @Test func noExpensesIsAnEmptyList() async {
        let repository = MockExpensesRepository(onPage: { _ throws(APIError) in CursorPage(items: [], nextCursor: nil) })
        let viewModel = ExpensesViewModel(context: ExpenseFixtures.context, repository: repository)

        await viewModel.load()

        #expect(viewModel.expenses.value == [])
    }

    @Test func aFailedLoadCanBeTriedAgain() async {
        let attempts = CallCounter()
        let repository = MockExpensesRepository(onPage: { _ throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw .transport(.notConnectedToInternet) }
            return ExpenseFixtures.page
        })
        let viewModel = ExpensesViewModel(context: ExpenseFixtures.context, repository: repository)

        await viewModel.load()
        guard case .failed(let problem) = viewModel.expenses else {
            Issue.record("expected a failure")
            return
        }
        #expect(problem.canRetry)

        await viewModel.load()
        #expect(viewModel.expenses.value?.count == 2)
    }

    @Test func aPlanIAmNoLongerInIsNotRetried() async {
        let repository = MockExpensesRepository(
            onPage: { _ throws(APIError) in throw ServerErrors.make(.notPlanMember, status: 403) },
            onBalances: { () throws(APIError) in throw ServerErrors.make(.notPlanMember, status: 403) })
        let viewModel = ExpensesViewModel(context: ExpenseFixtures.context, repository: repository)

        await viewModel.load()

        guard case .failed(let problem) = viewModel.expenses else {
            Issue.record("expected a failure")
            return
        }
        #expect(!problem.canRetry)
    }

    @Test func morePagesAreAppendedWithoutDuplicates() async {
        let repository = MockExpensesRepository(onPage: { page throws(APIError) in
            page.cursor == nil
                ? CursorPage(items: [ExpenseFixtures.dinner], nextCursor: "c-1")
                : CursorPage(items: [ExpenseFixtures.dinner, ExpenseFixtures.ramen], nextCursor: nil)
        })
        let viewModel = ExpensesViewModel(context: ExpenseFixtures.context, repository: repository)
        await viewModel.load()
        #expect(viewModel.hasMore)

        await viewModel.loadMore()

        #expect(viewModel.expenses.value?.map(\.id) == ["e-dinner", "e-ramen"])
        #expect(!viewModel.hasMore)
        #expect(repository.calls.pages.last == PageRequest(cursor: "c-1", limit: 30))
    }

    @Test func aPageFromBeforeARefreshIsDropped() async throws {
        let gate = Gate()
        let firstPages = CallCounter()
        let repository = MockExpensesRepository(onPage: { page throws(APIError) in
            if page.cursor == "c-1" {
                await gate.pass()
                return CursorPage(items: [ExpenseFixtures.ramen], nextCursor: nil)
            }
            firstPages.increment()
            return firstPages.value == 1
                ? CursorPage(items: [ExpenseFixtures.dinner], nextCursor: "c-1")
                : CursorPage(items: [ExpenseFixtures.ramen, ExpenseFixtures.dinner], nextCursor: "c-2")
        })
        let viewModel = ExpensesViewModel(context: ExpenseFixtures.context, repository: repository)
        await viewModel.load()

        let more = Task { await viewModel.loadMore() }
        await gate.waitUntilReached()
        await viewModel.load()
        gate.open()
        await more.value

        #expect(viewModel.expenses.value?.map(\.id) == ["e-ramen", "e-dinner"])
        #expect(viewModel.nextCursor == "c-2")
    }

    @Test func oneEventsListAsksOnlyForItsExpensesAndNoBalances() async {
        let repository = MockExpensesRepository(onPage: { page throws(APIError) in
            page.cursor == nil
                ? CursorPage(items: [ExpenseFixtures.dinner], nextCursor: "c-1")
                : CursorPage(items: [], nextCursor: nil)
        })
        let viewModel = ExpensesViewModel(context: ExpenseFixtures.context, eventId: "ev-dinner", repository: repository)

        await viewModel.load()
        await viewModel.loadMore()

        #expect(repository.calls.eventIds == ["ev-dinner", "ev-dinner"])
        #expect(repository.calls.balanceLoads == 0)
        #expect(viewModel.expenses.value?.map(\.id) == ["e-dinner"])
    }

    @Test func aDeletedExpenseLeavesAtOnceWithANotice() async {
        let viewModel = ExpensesViewModel(context: ExpenseFixtures.context, repository: MockExpensesRepository(
            onPage: { _ throws(APIError) in CursorPage(items: [ExpenseFixtures.ramen], nextCursor: nil) }))

        await viewModel.expenseDeleted(id: "e-dinner", title: "Dinner at Ramiro")

        #expect(viewModel.notice == "\u{201C}Dinner at Ramiro\u{201D} was deleted. Balances are updated.")
        #expect(viewModel.expenses.value?.map(\.id) == ["e-ramen"])
    }

    @Test func moneySignalsRefetchOthersDont() async throws {
        let repository = MockExpensesRepository()
        let realtime = FakeRealtimeClient()
        let viewModel = ExpensesViewModel(context: ExpenseFixtures.context, repository: repository, realtime: realtime)
        await viewModel.load()
        let runner = Task { await viewModel.followActivity() }
        defer { runner.cancel() }
        try await eventually("subscribed") { await realtime.subscriberCount(topic) == 1 }

        await realtime.deliver(.message(ChatTestData.typing(by: ChatFixtures.ben)), to: topic)
        await realtime.deliver(.message(ChatTestData.activity(.balancesChanged)), to: topic)

        try await eventually("a refetch") { repository.calls.balanceLoads == 2 }
        try await Task.sleep(for: .milliseconds(30))
        #expect(repository.calls.pages.count == 2)
    }
}
