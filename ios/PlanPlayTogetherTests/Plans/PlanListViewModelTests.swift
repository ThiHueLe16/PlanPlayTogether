import Foundation
import os
import Testing
@testable import PlanPlayTogether

@MainActor
struct PlanListViewModelTests {
    nonisolated private static func plan(_ id: String) -> PlanSummary {
        PlanSummary(
            id: id, title: id, destination: nil, startDate: CalendarDate("2026-12-12")!,
            endDate: CalendarDate("2026-12-12")!, currency: "EUR", coverUrl: nil, memberAvatars: [], memberCount: 1,
            unread: .zero, myNetBalance: .zero("EUR"))
    }

    @Test func loadsTheFirstPage() async {
        let viewModel = PlanListViewModel(repository: MockPlansRepository())

        await viewModel.load()

        #expect(viewModel.state.value == [PlanFixtures.lisbon])
        #expect(!viewModel.hasMore)
    }

    @Test func noPlansIsAnEmptyList() async {
        let viewModel = PlanListViewModel(repository: MockPlansRepository(onPage: { _ throws(APIError) in
            CursorPage(items: [], nextCursor: nil)
        }))

        await viewModel.load()

        #expect(viewModel.state.value == [])
    }

    @Test func aFailedFirstLoadCanBeRetried() async {
        let calls = CallCounter()
        let viewModel = PlanListViewModel(repository: MockPlansRepository(onPage: { _ throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw .transport(.notConnectedToInternet) }
            return CursorPage(items: [Self.plan("a")], nextCursor: nil)
        }))

        await viewModel.load()
        guard case .failed(let error) = viewModel.state else { Issue.record("expected a failure"); return }
        #expect(error.canRetry)

        await viewModel.load()
        #expect(viewModel.state.value?.map(\.id) == ["a"])
    }

    @Test func loadsMorePagesWithoutDuplicates() async throws {
        let repository = MockPlansRepository(onPage: { page throws(APIError) in
            page.cursor == nil
                ? CursorPage(items: [Self.plan("a"), Self.plan("b")], nextCursor: "c2")
                : CursorPage(items: [Self.plan("b"), Self.plan("c")], nextCursor: nil)
        })
        let viewModel = PlanListViewModel(repository: repository)

        await viewModel.load()
        #expect(viewModel.hasMore)
        await viewModel.loadMore()
        await viewModel.loadMore()

        #expect(viewModel.state.value?.map(\.id) == ["a", "b", "c"])
        #expect(repository.calls.pages.map(\.cursor) == [nil, "c2"])
    }

    @Test func aFailedRefreshKeepsTheList() async {
        let calls = CallCounter()
        let viewModel = PlanListViewModel(repository: MockPlansRepository(onPage: { _ throws(APIError) in
            calls.increment()
            if calls.value == 2 { throw .transport(.timedOut) }
            return CursorPage(items: [Self.plan("a")], nextCursor: nil)
        }))

        await viewModel.load()
        await viewModel.load()

        #expect(viewModel.state.value?.map(\.id) == ["a"])
        #expect(viewModel.listProblem != nil)
        await viewModel.load()
        #expect(viewModel.listProblem == nil)
    }

    @Test func aNextPageArrivingAfterARefreshIsDropped() async {
        let gate = Gate()
        let refreshed = OSAllocatedUnfairLock(initialState: false)
        let viewModel = PlanListViewModel(repository: MockPlansRepository(onPage: { page throws(APIError) in
            if page.cursor != nil {
                await gate.pass()
                return CursorPage(items: [Self.plan("old-page-2")], nextCursor: nil)
            }
            let isRefresh = refreshed.withLock { done in defer { done = true }; return done }
            return CursorPage(items: [Self.plan(isRefresh ? "new" : "a")], nextCursor: "c2")
        }))
        await viewModel.load()

        let more = Task { await viewModel.loadMore() }
        await gate.waitUntilReached()
        await viewModel.load()
        gate.open()
        await more.value

        #expect(viewModel.state.value?.map(\.id) == ["new"])
    }

    @Test func noNextPageWhileTheFirstPageReloads() async {
        let gate = Gate()
        let refreshes = CallCounter()
        let repository = MockPlansRepository(onPage: { page throws(APIError) in
            if page.cursor == nil {
                refreshes.increment()
                if refreshes.value == 2 { await gate.pass() }
                return CursorPage(items: [Self.plan(refreshes.value == 1 ? "a" : "new")], nextCursor: "c2")
            }
            return CursorPage(items: [Self.plan("old-page-2")], nextCursor: nil)
        })
        let viewModel = PlanListViewModel(repository: repository)
        await viewModel.load()

        let refresh = Task { await viewModel.load() }
        await gate.waitUntilReached()
        await viewModel.loadMore() // the last row appeared during pull to refresh
        gate.open()
        await refresh.value

        #expect(viewModel.state.value?.map(\.id) == ["new"])
        #expect(viewModel.hasMore)
        #expect(repository.calls.pages.map(\.cursor) == [nil, nil])
    }

    @Test func aRejoinedPlanGoesWhereTheOrderPutsItAndAKnownOneStaysInPlace() async {
        let viewModel = PlanListViewModel(repository: MockPlansRepository(onPage: { _ throws(APIError) in
            CursorPage(items: [Self.plan("a"), PlanFixtures.lisbon], nextCursor: nil)
        }), today: { CalendarDate("2026-12-30")! })
        await viewModel.load()

        await viewModel.show(PlanFixtures.lisbonDetail) // "Open plan" on an invite for a plan I'm in
        #expect(viewModel.state.value?.map(\.id) == ["a", PlanFixtures.lisbon.id])

        viewModel.remove(planId: PlanFixtures.lisbon.id)
        await viewModel.show(PlanFixtures.lisbonDetail) // joined again
        #expect(viewModel.state.value?.map(\.id) == [PlanFixtures.lisbon.id, "a"])
    }

    @Test func showingAPlanBeforeTheListLoadedLoadsTheList() async {
        let viewModel = PlanListViewModel(repository: MockPlansRepository(onPage: { _ throws(APIError) in
            CursorPage(items: [Self.plan("a"), PlanFixtures.lisbon], nextCursor: nil)
        }))

        await viewModel.show(PlanFixtures.lisbonDetail)

        #expect(viewModel.state.value?.map(\.id) == ["a", PlanFixtures.lisbon.id])
    }

    @Test func aRemovedPlanDoesNotComeBackWithALateAnswer() async {
        let viewModel = PlanListViewModel(repository: MockPlansRepository(onPage: { _ throws(APIError) in
            CursorPage(items: [Self.plan("a"), Self.plan("gone")], nextCursor: nil)
        }))
        await viewModel.load()

        viewModel.remove(planId: "gone")
        await viewModel.load()

        #expect(viewModel.state.value?.map(\.id) == ["a"])
    }

    @Test func freshDetailUpdatesItsRow() async {
        let viewModel = PlanListViewModel(repository: MockPlansRepository())
        await viewModel.load()
        let fresher = PlanDetail(
            id: PlanFixtures.lisbon.id, title: "Lisbon!", destination: nil, description: nil,
            startDate: PlanFixtures.lisbon.startDate, endDate: PlanFixtures.lisbon.endDate, currency: "EUR",
            coverUrl: nil, memberAvatars: [], memberCount: 6, unread: .zero, myNetBalance: .zero("EUR"),
            days: [], myRole: .member, createdBy: PlanFixtures.anna, version: 4)

        viewModel.update(fresher)

        #expect(viewModel.state.value?.first?.title == "Lisbon!")
        #expect(viewModel.state.value?.first?.unread == .zero)
    }
}
