import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct PairwiseBalanceViewModelTests {
    private func makeViewModel(
        with user: UserSummary = SettlementFixtures.maya,
        repository: MockSettlementsRepository = MockSettlementsRepository(),
        realtime: FakeRealtimeClient = FakeRealtimeClient()
    ) -> PairwiseBalanceViewModel {
        PairwiseBalanceViewModel(
            context: SettlementFixtures.context, counterparty: user,
            services: SettlementTestData.services(repository: repository, realtime: realtime))
    }

    @Test func iCanSettleUpWithSomeoneIOwe() async {
        let viewModel = makeViewModel()

        await viewModel.load()

        #expect(viewModel.state.value == SettlementFixtures.withMaya)
        #expect(viewModel.owed == SettlementFixtures.eur(1_450))
        #expect(viewModel.pending == nil)
        #expect(viewModel.canSettleUp)
        #expect(viewModel.settleUpBlocker == nil)
    }

    @Test func nothingToSettleWithSomeoneWhoOwesMe() async {
        let viewModel = makeViewModel(with: SettlementFixtures.ben)

        await viewModel.load()

        #expect(viewModel.owed == nil)
        #expect(!viewModel.canSettleUp)
    }

    @Test func findsThePendingPaymentOfThisPairOnly() async {
        let repository = MockSettlementsRepository()
        let viewModel = makeViewModel(with: SettlementFixtures.ben, repository: repository)

        await viewModel.load()

        #expect(viewModel.pending?.id == SettlementFixtures.pendingFromBen.id)
        #expect(repository.calls.lists.map(\.status) == [nil])
        // With Maya, Ben's payment to me is not ours.
        let withMaya = makeViewModel(repository: repository)
        await withMaya.load()
        #expect(withMaya.pending == nil)
    }

    @Test func everyPaymentOfThePairOpensFromItsLine() async throws {
        let viewModel = makeViewModel()

        await viewModel.load()

        #expect(viewModel.payments.map(\.id) == ["s-confirmed"])
        let pair = try #require(viewModel.state.value)
        let paymentLine = try #require(pair.items.first { $0.type == .settlement })
        let expenseLine = try #require(pair.items.first { $0.type == .expense })
        #expect(viewModel.payment(for: paymentLine) == SettlementFixtures.confirmedToMaya)
        #expect(viewModel.payment(for: expenseLine) == nil)
        #expect(viewModel.unsettledPayments.isEmpty)   // a confirmed payment is a line of the balance
    }

    @Test func rejectedAndCancelledPaymentsAreListedApart() async {
        let viewModel = makeViewModel(with: SettlementFixtures.ben)

        await viewModel.load()

        #expect(viewModel.pending?.id == "s-pending")
        #expect(viewModel.unsettledPayments.map(\.id) == ["s-rejected"])
    }

    @Test func aPendingPaymentBlocksSettlingUp() async {
        let repository = MockSettlementsRepository(onList: { _, _ throws(APIError) in
            CursorPage(items: [SettlementTestData.pendingToMaya], nextCursor: nil)
        })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()

        #expect(viewModel.pending?.id == "s-mine")
        #expect(!viewModel.canSettleUp)
        #expect(viewModel.settleUpBlocker != nil)
    }

    @Test func looksThroughLaterPagesForThePendingPayment() async {
        let repository = MockSettlementsRepository(onList: { _, page throws(APIError) in
            page.cursor == nil
                ? CursorPage(items: [SettlementFixtures.pendingFromBen], nextCursor: "c2")
                : CursorPage(items: [SettlementTestData.pendingToMaya], nextCursor: nil)
        })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()

        #expect(viewModel.pending?.id == "s-mine")
        #expect(repository.calls.lists.map(\.page.cursor) == [nil, "c2"])
        #expect(repository.calls.lists.allSatisfy { $0.page.limit == PageRequest.maxLimit })
    }

    @Test func noSettlingUpWithSomeoneWhoLeft() async {
        let former = UserSummary(id: SettlementTestData.maya, displayName: "Maya", isFormerMember: true)
        let repository = MockSettlementsRepository(onPair: { _ throws(APIError) in
            SettlementTestData.pair(net: -500, with: former)
        })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()

        #expect(viewModel.owed != nil)
        #expect(!viewModel.canSettleUp)
        #expect(viewModel.settleUpBlocker == "Maya has left the plan.")
    }

    @Test func aPlanThatIsGoneCantBeRetried() async {
        let repository = MockSettlementsRepository(onPair: { _ throws(APIError) in
            throw ServerErrors.make(.notPlanMember, status: 403)
        })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()

        #expect(viewModel.state == .failed(SettlementProblems.unavailable))
    }

    @Test func aFailedRefreshKeepsWhatWasShown() async {
        let attempts = CallCounter()
        let repository = MockSettlementsRepository(onPair: { _ throws(APIError) in
            attempts.increment()
            if attempts.value > 1 { throw .transport(.notConnectedToInternet) }
            return SettlementFixtures.withMaya
        })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()
        await viewModel.load()

        #expect(viewModel.state.value == SettlementFixtures.withMaya)
        #expect(viewModel.refreshProblem != nil)
    }

    @Test func refetchesWhenMoneyChangesButNotOnTyping() async throws {
        let realtime = FakeRealtimeClient()
        let repository = MockSettlementsRepository()
        let viewModel = makeViewModel(repository: repository, realtime: realtime)
        await viewModel.load()
        let topic = PlanTopics.activity(planId: SettlementFixtures.context.planId)
        let runner = Task { await viewModel.followActivity() }
        defer { runner.cancel() }
        try await eventually("subscribed") { await realtime.subscriberCount(topic) == 1 }

        await realtime.deliver(.message(ChatTestData.activity(.typing)), to: topic)
        await realtime.deliver(.message(ChatTestData.activity(.expenseChanged)), to: topic)

        try await eventually("a refetch") { repository.calls.pairLoads.count == 2 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(repository.calls.pairLoads.count == 2)
    }

    @Test func aSentPaymentShowsItsNoticeAndReloads() async {
        let repository = MockSettlementsRepository()
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()

        await viewModel.settleUpFinished(notice: "Already waiting")

        #expect(viewModel.notice == "Already waiting")
        #expect(repository.calls.pairLoads.count == 2)
    }
}
