import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct ItineraryViewModelTests {
    private func makeViewModel(_ repository: MockItineraryRepository = MockItineraryRepository()) -> ItineraryViewModel {
        ItineraryViewModel(context: ItineraryFixtures.context, repository: repository)
    }

    @Test func loadsEveryDayAndTheIdeas() async {
        let viewModel = makeViewModel()

        await viewModel.load()

        #expect(viewModel.state.value == ItineraryFixtures.itinerary)
        #expect(viewModel.dayNumber(of: ItineraryFixtures.days[1]) == 2)
        #expect(viewModel.dayNumber(of: CalendarDate("2027-01-01")!) == nil)
    }

    @Test func aFailedFirstLoadCanBeRetried() async {
        let calls = CallCounter()
        let viewModel = makeViewModel(MockItineraryRepository(onItinerary: { () throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw .transport(.notConnectedToInternet) }
            return ItineraryFixtures.emptyItinerary
        }))

        await viewModel.load()
        guard case .failed(let error) = viewModel.state else { Issue.record("expected a failure"); return }
        #expect(error.canRetry)

        await viewModel.load()
        #expect(viewModel.state.value == ItineraryFixtures.emptyItinerary)
    }

    @Test func aFailedRefreshKeepsTheItinerary() async {
        let calls = CallCounter()
        let viewModel = makeViewModel(MockItineraryRepository(onItinerary: { () throws(APIError) in
            calls.increment()
            if calls.value == 2 { throw .transport(.timedOut) }
            return ItineraryFixtures.itinerary
        }))
        await viewModel.load()

        await viewModel.load()

        #expect(viewModel.state.value == ItineraryFixtures.itinerary)
        #expect(viewModel.refreshProblem != nil)
    }

    @Test func aPlanImNoLongerInSaysSo() async {
        let viewModel = makeViewModel(MockItineraryRepository(onItinerary: { () throws(APIError) in
            throw ServerErrors.make(.notPlanMember, status: 403)
        }))

        await viewModel.load()

        guard case .failed(let error) = viewModel.state else { Issue.record("expected a failure"); return }
        #expect(!error.canRetry)
    }

    @Test func aDeletedEventLeavesAtOnceAndExplainsItsExpenses() async {
        let gate = Gate()
        let calls = CallCounter()
        let viewModel = makeViewModel(MockItineraryRepository(onItinerary: { () throws(APIError) in
            calls.increment()
            if calls.value == 2 { await gate.pass() }
            return ItineraryFixtures.itinerary
        }))
        await viewModel.load()

        let deleting = Task {
            await viewModel.eventDeleted(id: "e-dinner", title: "Dinner", result: MockItineraryRepository.deletion)
        }
        await gate.waitUntilReached()
        #expect(viewModel.state.value?.days.first?.events.isEmpty == true)
        #expect(viewModel.notice?.contains("2") == true)
        gate.open()
        await deleting.value
    }

    @Test func theLatestItineraryDecidesThePlansDays() async {
        let longer = Itinerary(
            days: (ItineraryFixtures.days + [CalendarDate("2026-12-15")!]).map { ItineraryDay(date: $0, events: []) },
            ideas: [])
        let viewModel = makeViewModel(MockItineraryRepository(onItinerary: { () throws(APIError) in longer }))
        #expect(viewModel.currentContext.days == ItineraryFixtures.days)

        await viewModel.load()

        #expect(viewModel.currentContext.days.count == 4)
        #expect(viewModel.currentContext.endDate == CalendarDate("2026-12-15"))
        #expect(viewModel.dayNumber(of: CalendarDate("2026-12-15")!) == 4)
    }

    @Test func anEventDeletedBySomeoneElseIsExplained() async {
        let viewModel = makeViewModel()
        await viewModel.load()

        await viewModel.eventGone(id: "e-dinner", title: "Dinner")

        #expect(viewModel.notice?.contains("Dinner") == true)
    }

    @Test func theNoticeSaysWhatHappenedToTheExpenses() {
        let none = EventDeletionResult(movedExpenseCount: 0, deletedExpenseCount: 0, deletedPhotoCount: 4)
        let both = EventDeletionResult(movedExpenseCount: 1, deletedExpenseCount: 3, deletedPhotoCount: 0)
        #expect(ItineraryViewModel.deletionNotice(title: "Dinner", result: none) == nil)
        let text = ItineraryViewModel.deletionNotice(title: "Dinner", result: both)
        #expect(text?.contains("3") == true)
        #expect(text?.contains("1") == true)
    }
}
