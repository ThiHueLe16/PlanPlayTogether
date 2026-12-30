import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct PlanSpendingViewModelTests {
    private let topic = PlanTopics.activity(planId: ExpenseFixtures.context.planId)

    @Test func loadsTheTotalAndPutsMeFirstThenByName() async {
        let viewModel = PlanSpendingViewModel(
            context: ExpenseFixtures.context, repository: MockExpensesRepository(),
            currentUser: MockCurrentUser(id: ExpenseTestData.maya))

        await viewModel.load()

        #expect(viewModel.state.value?.total == ExpenseFixtures.eur(21_760))
        #expect(viewModel.people.map(\.user.id) == [ExpenseTestData.maya, ExpenseTestData.anna, ExpenseTestData.ben])
        #expect(viewModel.isMe(viewModel.people[0]))
        #expect(!viewModel.isMe(viewModel.people[1]))
    }

    @Test func formerMembersComeLast() async {
        let former = PersonSpending(
            user: UserSummary(id: "u-aaron", displayName: "Aaron", isFormerMember: true), share: ExpenseFixtures.eur(500),
            paidForExpenses: ExpenseFixtures.eur(0), paymentsSent: ExpenseFixtures.eur(500),
            paymentsReceived: ExpenseFixtures.eur(0), paidSoFar: ExpenseFixtures.eur(500),
            stillToPay: ExpenseFixtures.eur(0), toGetBack: ExpenseFixtures.eur(0), owes: [], owedBy: [])
        let spending = PlanSpending(
            currency: "EUR", total: ExpenseFixtures.spending.total, members: [former] + ExpenseFixtures.spending.members)
        let viewModel = PlanSpendingViewModel(
            context: ExpenseFixtures.context,
            repository: MockExpensesRepository(onSpending: { () throws(APIError) in spending }),
            currentUser: MockCurrentUser(id: ExpenseTestData.anna))

        await viewModel.load()

        #expect(viewModel.people.map(\.user.id) == [ExpenseTestData.anna, ExpenseTestData.ben, ExpenseTestData.maya, "u-aaron"])
    }

    @Test func everySamplePersonAddsUp() {
        for person in ExpenseFixtures.spending.members {
            let paidSoFar = person.paidForExpenses.amountMinor + person.paymentsSent.amountMinor
                - person.paymentsReceived.amountMinor
            #expect(person.paidSoFar.amountMinor == paidSoFar)
            #expect(person.share.amountMinor
                == person.paidSoFar.amountMinor + person.stillToPay.amountMinor - person.toGetBack.amountMinor)
            #expect(person.stillToPay.amountMinor == person.owes.map(\.amount.amountMinor).reduce(0, +))
            #expect(person.toGetBack.amountMinor == person.owedBy.map(\.amount.amountMinor).reduce(0, +))
        }
        #expect(ExpenseFixtures.spending.total.amountMinor
            == ExpenseFixtures.spending.members.map(\.share.amountMinor).reduce(0, +))
        #expect(ExpenseFixtures.settledPerson.isSettled)
        #expect(!ExpenseFixtures.spending.members[0].isSettled)
    }

    @Test func aFailedFirstLoadCanBeTriedAgain() async {
        let attempts = CallCounter()
        let repository = MockExpensesRepository(onSpending: { () throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw .transport(.timedOut) }
            return ExpenseFixtures.spending
        })
        let viewModel = PlanSpendingViewModel(context: ExpenseFixtures.context, repository: repository)

        await viewModel.load()
        guard case .failed(let problem) = viewModel.state else {
            Issue.record("expected a failure, got \(viewModel.state)")
            return
        }
        #expect(problem.canRetry)

        await viewModel.load()
        #expect(viewModel.state.value == ExpenseFixtures.spending)
    }

    @Test func aFailedRefreshKeepsWhatIsShown() async {
        let attempts = CallCounter()
        let repository = MockExpensesRepository(onSpending: { () throws(APIError) in
            attempts.increment()
            if attempts.value > 1 { throw .transport(.timedOut) }
            return ExpenseFixtures.spending
        })
        let viewModel = PlanSpendingViewModel(context: ExpenseFixtures.context, repository: repository)

        await viewModel.load()
        await viewModel.load()

        #expect(viewModel.state.value == ExpenseFixtures.spending)
        #expect(viewModel.refreshProblem != nil)
    }

    @Test func aPlanIAmNoLongerInIsNotRetried() async {
        let repository = MockExpensesRepository(onSpending: { () throws(APIError) in
            throw ServerErrors.make(.notPlanMember, status: 403)
        })
        let viewModel = PlanSpendingViewModel(context: ExpenseFixtures.context, repository: repository)

        await viewModel.load()

        guard case .failed(let problem) = viewModel.state else {
            Issue.record("expected a failure, got \(viewModel.state)")
            return
        }
        #expect(!problem.canRetry)
    }

    @Test func moneySignalsRefetchTypingDoesNot() async throws {
        let repository = MockExpensesRepository()
        let realtime = FakeRealtimeClient()
        let viewModel = PlanSpendingViewModel(context: ExpenseFixtures.context, repository: repository, realtime: realtime)
        await viewModel.load()
        let runner = Task { await viewModel.followActivity() }
        defer { runner.cancel() }
        try await eventually("subscribed") { await realtime.subscriberCount(topic) == 1 }

        await realtime.deliver(.message(ChatTestData.typing(by: ChatFixtures.ben)), to: topic)
        await realtime.deliver(.message(ChatTestData.activity(.expenseChanged)), to: topic)

        try await eventually("a refetch") { repository.calls.spendingLoads == 2 }
        try await Task.sleep(for: .milliseconds(30))
        #expect(repository.calls.spendingLoads == 2)
    }
}
