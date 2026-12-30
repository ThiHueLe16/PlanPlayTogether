import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct SettlementsViewModelTests {
    private func makeViewModel(
        repository: MockSettlementsRepository = MockSettlementsRepository(),
        realtime: FakeRealtimeClient = FakeRealtimeClient()
    ) -> SettlementsViewModel {
        SettlementsViewModel(
            context: SettlementFixtures.context,
            services: SettlementTestData.services(repository: repository, realtime: realtime))
    }

    @Test func groupsByWhoDecides() async {
        let repository = MockSettlementsRepository(onList: { _, _ throws(APIError) in
            CursorPage(items: [
                SettlementFixtures.pendingFromBen, SettlementTestData.pendingToMaya,
                SettlementFixtures.confirmedToMaya, SettlementFixtures.rejectedFromBen,
            ], nextCursor: nil)
        })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()

        #expect(viewModel.waitingForMe.map(\.id) == ["s-pending"])
        #expect(viewModel.waitingForOthers.map(\.id) == ["s-mine"])
        #expect(viewModel.history.map(\.id) == ["s-confirmed", "s-rejected"])
        #expect(repository.calls.lists.first?.status == nil)
    }

    @Test func pagesThroughOlderPaymentsWithoutDuplicates() async {
        let repository = MockSettlementsRepository(onList: { _, page throws(APIError) in
            page.cursor == nil
                ? CursorPage(items: [SettlementFixtures.pendingFromBen], nextCursor: "c2")
                : CursorPage(items: [SettlementFixtures.pendingFromBen, SettlementFixtures.confirmedToMaya], nextCursor: nil)
        })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()
        #expect(viewModel.hasMore)
        await viewModel.loadMore()

        #expect(viewModel.state.value?.map(\.id) == ["s-pending", "s-confirmed"])
        #expect(!viewModel.hasMore)
    }

    @Test func aReloadDuringAnOlderPageDropsThatPage() async throws {
        let gate = Gate()
        let repository = MockSettlementsRepository(onList: { _, page throws(APIError) in
            if page.cursor == nil {
                return CursorPage(items: [SettlementFixtures.pendingFromBen], nextCursor: "c2")
            }
            await gate.pass()
            return CursorPage(items: [SettlementFixtures.rejectedFromBen], nextCursor: nil)
        })
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()

        let more = Task { await viewModel.loadMore() }
        try await eventually("the older page was asked for") { repository.calls.lists.count == 2 }
        await viewModel.load()
        gate.open()
        await more.value

        #expect(viewModel.state.value?.map(\.id) == ["s-pending"])
        #expect(viewModel.hasMore)
    }

    @Test func aDecisionShowsAtOnceAndReloads() async {
        let repository = MockSettlementsRepository()
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()

        await viewModel.apply(SettlementTestData.decided(SettlementFixtures.pendingFromBen, as: .confirmed))

        #expect(repository.calls.lists.count == 2)
    }

    @Test func emptyWhenNoPayments() async {
        let repository = MockSettlementsRepository(onList: { _, _ throws(APIError) in CursorPage(items: [], nextCursor: nil) })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()

        #expect(viewModel.state.value?.isEmpty == true)
    }

    @Test func aPlanThatIsGoneCantBeRetried() async {
        let repository = MockSettlementsRepository(onList: { _, _ throws(APIError) in
            throw ServerErrors.make(.planNotFound, status: 404)
        })
        let viewModel = makeViewModel(repository: repository)

        await viewModel.load()

        #expect(viewModel.state == .failed(SettlementProblems.unavailable))
    }

    @Test func refetchesWhenAPaymentChanges() async throws {
        let realtime = FakeRealtimeClient()
        let repository = MockSettlementsRepository()
        let viewModel = makeViewModel(repository: repository, realtime: realtime)
        await viewModel.load()
        let topic = PlanTopics.activity(planId: SettlementFixtures.context.planId)
        let runner = Task { await viewModel.followActivity() }
        defer { runner.cancel() }
        try await eventually("subscribed") { await realtime.subscriberCount(topic) == 1 }

        await realtime.deliver(.message(ChatTestData.activity(.eventChanged)), to: topic)
        await realtime.deliver(.message(ChatTestData.activity(.settlementChanged, entityId: "s-pending")), to: topic)

        try await eventually("a refetch") { repository.calls.lists.count == 2 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(repository.calls.lists.count == 2)
    }
}
