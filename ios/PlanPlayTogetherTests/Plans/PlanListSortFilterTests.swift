import Foundation
import os
import Testing
@testable import PlanPlayTogether

/// The plan list's sort and status choices (`PlanListViewModel`).
@MainActor
struct PlanListSortFilterTests {
    nonisolated private static let today = CalendarDate("2030-06-15")!

    nonisolated private static func plan(_ id: String, _ start: String, _ end: String) -> PlanSummary {
        PlanSummary(
            id: id, title: id, destination: nil, startDate: CalendarDate(start)!, endDate: CalendarDate(end)!,
            currency: "EUR", coverUrl: nil, memberAvatars: [], memberCount: 1, unread: .zero,
            myNetBalance: .zero("EUR"))
    }

    nonisolated private static func detail(of plan: PlanSummary) -> PlanDetail {
        let base = PlanFixtures.lisbonDetail
        return PlanDetail(
            id: plan.id, title: plan.title, destination: plan.destination, description: nil,
            startDate: plan.startDate, endDate: plan.endDate, currency: plan.currency, coverUrl: nil,
            memberAvatars: [], memberCount: 1, unread: .zero, myNetBalance: plan.myNetBalance, days: [plan.startDate],
            myRole: base.myRole, createdBy: base.createdBy, version: 0)
    }

    @Test func openingAsksForTheSmartOrderOnMyLocalDay() async {
        let repository = MockPlansRepository()
        let viewModel = PlanListViewModel(repository: repository, today: { Self.today })

        await viewModel.load()

        #expect(repository.calls.orders == [PlanListOrder(sort: .smart, status: .all, today: Self.today)])
        #expect(viewModel.sort == .smart)
        #expect(viewModel.status == .all)
    }

    @Test func aNewChoiceReloadsAndItsNextPagesKeepTheSameOrderAndDay() async {
        let day = OSAllocatedUnfairLock(initialState: Self.today)
        let repository = MockPlansRepository(onPage: { page throws(APIError) in
            page.cursor == nil
                ? CursorPage(items: [Self.plan("a", "2030-07-01", "2030-07-02")], nextCursor: "c-1")
                : CursorPage(items: [Self.plan("b", "2030-08-01", "2030-08-02")], nextCursor: nil)
        })
        let viewModel = PlanListViewModel(repository: repository, today: { day.withLock { $0 } })
        await viewModel.load()

        await viewModel.choose(status: .upcoming)
        day.withLock { $0 = CalendarDate("2030-06-16")! }   // midnight passes while scrolling
        await viewModel.loadMore()

        let upcoming = PlanListOrder(sort: .smart, status: .upcoming, today: Self.today)
        #expect(repository.calls.orders == [PlanListOrder(sort: .smart, status: .all, today: Self.today), upcoming, upcoming])
        #expect(repository.calls.pages.map(\.cursor) == [nil, nil, "c-1"])
        #expect(viewModel.state.value?.map(\.id) == ["a", "b"])
        #expect(!viewModel.isReordering)

        await viewModel.choose(sort: .newestFirst)
        #expect(repository.calls.orders.last == PlanListOrder(sort: .newestFirst, status: .upcoming,
                                                             today: CalendarDate("2030-06-16")!))
    }

    @Test func choosingWhatIsAlreadyChosenDoesNothing() async {
        let repository = MockPlansRepository()
        let viewModel = PlanListViewModel(repository: repository, today: { Self.today })
        await viewModel.load()

        await viewModel.choose(status: .all)
        await viewModel.choose(sort: .smart)

        #expect(repository.calls.pages.count == 1)
    }

    @Test func aChoiceThatFailsToLoadGoesBackToWhatIsShown() async {
        let attempts = CallCounter()
        let repository = MockPlansRepository(onPage: { _ throws(APIError) in
            attempts.increment()
            if attempts.value > 1 { throw .transport(.timedOut) }
            return CursorPage(items: [PlanFixtures.lisbon], nextCursor: nil)
        })
        let viewModel = PlanListViewModel(repository: repository, today: { Self.today })
        await viewModel.load()

        await viewModel.choose(status: .past)

        #expect(viewModel.status == .all)
        #expect(viewModel.state.value == [PlanFixtures.lisbon])
        #expect(viewModel.listProblem != nil)
        #expect(!viewModel.isReordering)
    }

    @Test func aRefreshDuringAChoiceKeepsTheChipsAndTheListInStep() async {
        let gate = Gate()
        let attempts = CallCounter()
        let repository = MockPlansRepository(onPage: { _ throws(APIError) in
            attempts.increment()
            if attempts.value == 2 { await gate.pass() }   // the choice's load, overtaken by the refresh
            return CursorPage(items: [Self.plan("p\(attempts.value)", "2030-01-01", "2030-01-02")], nextCursor: nil)
        })
        let viewModel = PlanListViewModel(repository: repository, today: { Self.today })
        await viewModel.load()

        let choice = Task { await viewModel.choose(status: .past) }
        await gate.waitUntilReached()
        await viewModel.load()   // pull to refresh, also Past
        gate.open()
        await choice.value

        #expect(viewModel.status == .past)
        #expect(repository.calls.orders.last == PlanListOrder(sort: .smart, status: .past, today: Self.today))
        #expect(viewModel.state.value?.map(\.id) == ["p3"])
        #expect(!viewModel.isReordering)
    }

    @Test func aFailedRefreshDuringAChoicePutsTheChipsBackToTheShownList() async {
        let gate = Gate()
        let attempts = CallCounter()
        let repository = MockPlansRepository(onPage: { _ throws(APIError) in
            attempts.increment()
            let attempt = attempts.value
            if attempt == 2 { await gate.pass() }
            if attempt == 3 { throw .transport(.timedOut) }
            return CursorPage(items: [PlanFixtures.lisbon], nextCursor: nil)
        })
        let viewModel = PlanListViewModel(repository: repository, today: { Self.today })
        await viewModel.load()

        let choice = Task { await viewModel.choose(status: .past) }
        await gate.waitUntilReached()
        await viewModel.load()
        gate.open()
        await choice.value

        #expect(viewModel.status == .all)
        #expect(viewModel.listProblem != nil)
        #expect(!viewModel.isReordering)
    }

    @Test func aNewPlanGoesWhereTheOrderPutsItOrNowhereIfFilteredOut() async {
        let soon = Self.plan("soon", "2030-06-20", "2030-06-21")
        let later = Self.plan("later", "2030-09-01", "2030-09-02")
        let repository = MockPlansRepository(onPage: { _ throws(APIError) in
            CursorPage(items: [soon, later], nextCursor: nil)
        })
        let viewModel = PlanListViewModel(repository: repository, today: { Self.today })
        await viewModel.load()

        await viewModel.show(Self.detail(of: Self.plan("middle", "2030-07-01", "2030-07-03")))
        #expect(viewModel.state.value?.map(\.id) == ["soon", "middle", "later"])

        await viewModel.choose(status: .upcoming)
        await viewModel.show(Self.detail(of: Self.plan("over", "2030-01-01", "2030-01-02")))
        #expect(viewModel.state.value?.map(\.id) == ["soon", "later"], "a past plan is not upcoming")
    }

    @Test func aNewPlanAfterTheLoadedPagesComesWithThem() async {
        let repository = MockPlansRepository(onPage: { _ throws(APIError) in
            CursorPage(items: [Self.plan("soon", "2030-06-20", "2030-06-21")], nextCursor: "c-1")
        })
        let viewModel = PlanListViewModel(repository: repository, today: { Self.today })
        await viewModel.load()

        await viewModel.show(Self.detail(of: Self.plan("much-later", "2031-01-01", "2031-01-02")))

        #expect(viewModel.state.value?.map(\.id) == ["soon"])
    }
}
