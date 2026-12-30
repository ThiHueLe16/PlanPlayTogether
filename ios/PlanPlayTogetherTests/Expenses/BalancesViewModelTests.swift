import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct BalancesViewModelTests {
    @Test func openBalancesComeBeforeSettledOnes() async {
        let balances = Balances(
            currency: "EUR",
            me: MyBalance(
                net: ExpenseFixtures.eur(-500), totalOwedToMe: ExpenseFixtures.eur(0), totalIOwe: ExpenseFixtures.eur(500),
                members: [
                    MemberBalance(user: ExpenseFixtures.ben, net: ExpenseFixtures.eur(0), pendingSettlementId: nil),
                    MemberBalance(user: ExpenseFixtures.maya, net: ExpenseFixtures.eur(-500), pendingSettlementId: "s-1"),
                ]),
            groupPairs: [])
        let viewModel = BalancesViewModel(
            context: ExpenseFixtures.context,
            repository: MockExpensesRepository(onBalances: { () throws(APIError) in balances }),
            currentUser: MockCurrentUser(id: ExpenseTestData.anna))

        await viewModel.load()

        #expect(viewModel.openMembers.map(\.user.id) == [ExpenseTestData.maya])
        #expect(viewModel.settledMembers.map(\.user.id) == [ExpenseTestData.ben])
        #expect(viewModel.myId == ExpenseTestData.anna)
    }

    @Test func aFailedRefreshKeepsWhatIsShown() async {
        let attempts = CallCounter()
        let repository = MockExpensesRepository(onBalances: { () throws(APIError) in
            attempts.increment()
            if attempts.value > 1 { throw .transport(.timedOut) }
            return ExpenseFixtures.balances
        })
        let viewModel = BalancesViewModel(context: ExpenseFixtures.context, repository: repository)

        await viewModel.load()
        await viewModel.load()

        #expect(viewModel.state.value == ExpenseFixtures.balances)
        #expect(viewModel.refreshProblem != nil)
    }

    @Test func confirmedPaymentsRefetch() async throws {
        let repository = MockExpensesRepository()
        let realtime = FakeRealtimeClient()
        let topic = PlanTopics.activity(planId: ExpenseFixtures.context.planId)
        let viewModel = BalancesViewModel(context: ExpenseFixtures.context, repository: repository, realtime: realtime)
        await viewModel.load()
        let runner = Task { await viewModel.followActivity() }
        defer { runner.cancel() }
        try await eventually("subscribed") { await realtime.subscriberCount(topic) == 1 }

        await realtime.deliver(.message(ChatTestData.activity(.settlementChanged)), to: topic)

        try await eventually("a refetch") { repository.calls.balanceLoads == 2 }
    }
}
