import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct EventFormViewModelTests {
    private final class Saved {
        var events: [EventDetail] = []
    }

    private func makeViewModel(
        mode: EventFormMode = .create(dayDate: ItineraryFixtures.days[0]),
        repository: MockItineraryRepository = MockItineraryRepository(),
        saved: Saved = Saved()
    ) -> EventFormViewModel {
        EventFormViewModel(
            mode: mode, context: ItineraryFixtures.context, repository: repository,
            onSaved: { saved.events.append($0) })
    }

    @Test func createsAnEventOnTheChosenDay() async {
        let repository = MockItineraryRepository()
        let saved = Saved()
        let viewModel = makeViewModel(repository: repository, saved: saved)

        viewModel.draft.title = "Dinner"
        await viewModel.save()

        #expect(repository.calls.created.map(\.title) == ["Dinner"])
        #expect(repository.calls.created.first?.dayDate == ItineraryFixtures.days[0])
        #expect(saved.events == [ItineraryFixtures.dinnerDetail])
    }

    @Test func anInvalidFormIsNotSentAndShowsWhy() async {
        let repository = MockItineraryRepository()
        let viewModel = makeViewModel(repository: repository)
        #expect(viewModel.problem(for: .title) == nil)

        await viewModel.save()

        #expect(repository.calls.created.isEmpty)
        #expect(viewModel.problem(for: .title) != nil)
    }

    @Test func clearingTheStartClearsTheEnd() {
        let viewModel = makeViewModel()
        viewModel.setStartTime(ClockTime(hour: 9, minute: 0))
        viewModel.draft.endTime = ClockTime(hour: 10, minute: 0)

        viewModel.setStartTime(nil)

        #expect(viewModel.draft.endTime == nil)
    }

    @Test func atMostTenLinks() {
        let viewModel = makeViewModel()
        for _ in 0..<12 { viewModel.addLink() }

        #expect(viewModel.draft.links.count == 10)
        #expect(!viewModel.canAddLink)
        viewModel.removeLink(id: viewModel.draft.links[0].id)
        #expect(viewModel.canAddLink)
    }

    @Test func aServerLinkErrorLandsOnTheRowThatWasSent() async {
        let viewModel = makeViewModel(repository: MockItineraryRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.invalidField("links[1].url")
        }))
        viewModel.draft.title = "Dinner"
        viewModel.draft.links = [
            EventLinkDraft(url: "https://a.example"), EventLinkDraft(), EventLinkDraft(url: "https://b.example"),
        ]

        await viewModel.save()

        let third = viewModel.draft.links[2].id
        #expect(viewModel.problem(for: .link(third)) == "invalid")
        viewModel.draft.links[2].url = "https://c.example"
        #expect(viewModel.problem(for: .link(third)) == nil)
    }

    @Test func aDayNoLongerInThePlanBlamesTheDay() async {
        let viewModel = makeViewModel(repository: MockItineraryRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.make(.eventOutsidePlanDates, status: 422)
        }))
        viewModel.draft.title = "Dinner"

        await viewModel.save()

        #expect(viewModel.problem(for: .dayDate) != nil)
        viewModel.draft.dayDate = nil
        #expect(viewModel.problem(for: .dayDate) == nil)
    }

    @Test func someonePickedWhoLeftIsDroppedFromTheList() async {
        let left = MockItineraryRepository(
            onMembers: { () throws(APIError) in Array(ItineraryFixtures.members.prefix(2)) },
            onCreate: { _ throws(APIError) in throw ServerErrors.make(.participantNotMember, status: 422) })
        let viewModel = makeViewModel(repository: left)
        viewModel.draft.title = "Dinner"
        viewModel.draft.attendees = .only(["u-ben", "u-maya"])

        await viewModel.save()

        #expect(viewModel.draft.attendees == .only(["u-ben"]))
        #expect(viewModel.problem(for: .attendees) != nil)
    }

    @Test func pickingWhoGoesStartsFromEveryone() async {
        let viewModel = makeViewModel()
        await viewModel.loadMembers()

        viewModel.setEveryoneGoing(false)
        #expect(viewModel.draft.attendees == .only(["u-anna", "u-ben", "u-maya"]))
        viewModel.toggleAttendee("u-ben")
        #expect(viewModel.draft.attendees == .only(["u-anna", "u-maya"]))
    }

    @Test func everyoneStaysOnUntilTheMembersAreKnown() {
        let viewModel = makeViewModel()

        viewModel.setEveryoneGoing(false)

        #expect(viewModel.draft.attendees == .everyone)
    }

    // MARK: Editing

    @Test func anEventOnADayThisScreenDoesntKnowCanStillBeEdited() async {
        let laterDay = CalendarDate("2026-12-16")!
        let event = ItineraryTestData.dinner(dayDate: laterDay)
        let repository = MockItineraryRepository()
        let viewModel = makeViewModel(mode: .edit(event), repository: repository)
        #expect(viewModel.selectableDays.last == laterDay)

        viewModel.draft.notes = "New notes"
        await viewModel.save()

        #expect(repository.calls.updates.count == 1)
        #expect(viewModel.problem(for: .dayDate) == nil)
    }

    @Test func anEditSendsOnlyTheChangeWithTheVersion() async {
        let repository = MockItineraryRepository()
        let viewModel = makeViewModel(mode: .edit(ItineraryFixtures.dinnerDetail), repository: repository)
        #expect(!viewModel.hasChanges)

        viewModel.draft.dayDate = nil
        #expect(viewModel.hasChanges)
        await viewModel.save()

        var expected = UpdateEventBody(version: 2)
        expected.dayDate = .clear
        #expect(repository.calls.updates == [expected])
    }

    @Test func anEditWithoutChangesSendsNothing() async {
        let repository = MockItineraryRepository()
        let saved = Saved()
        let viewModel = makeViewModel(mode: .edit(ItineraryFixtures.dinnerDetail), repository: repository, saved: saved)

        await viewModel.save()

        #expect(repository.calls.updates.isEmpty)
        #expect(saved.events == [ItineraryFixtures.dinnerDetail])
        #expect(repository.calls.memberLoads == 0)
    }

    @Test func aConflictTakesTheirVersionAndKeepsMyRealEdits() async {
        let theirs = ItineraryTestData.dinner(title: "Their title", placeName: "Their place", version: 3)
        let calls = CallCounter()
        let repository = MockItineraryRepository(
            onEvent: { _ throws(APIError) in theirs },
            onUpdate: { _ throws(APIError) in
                calls.increment()
                if calls.value == 1 { throw ServerErrors.make(.versionConflict, status: 409) }
                return theirs
            })
        let viewModel = makeViewModel(mode: .edit(ItineraryFixtures.dinnerDetail), repository: repository)

        viewModel.draft.title += " "          // spaces only: theirs wins
        viewModel.draft.notes = "My notes"     // a real edit: mine stays
        await viewModel.save()

        #expect(viewModel.conflictNotice != nil)
        #expect(viewModel.draft.title == "Their title")
        #expect(viewModel.draft.placeName == "Their place")
        #expect(viewModel.draft.notes == "My notes")

        await viewModel.save()
        var expected = UpdateEventBody(version: 3)
        expected.notes = .set("My notes")
        #expect(repository.calls.updates.last == expected)
    }

    @Test func aConflictOnADeletedEventSaysSo() async {
        let viewModel = makeViewModel(
            mode: .edit(ItineraryFixtures.dinnerDetail),
            repository: MockItineraryRepository(
                onEvent: { _ throws(APIError) in throw ServerErrors.make(.eventNotFound, status: 404) },
                onUpdate: { _ throws(APIError) in throw ServerErrors.make(.versionConflict, status: 409) }))

        viewModel.draft.notes = "Mine"
        await viewModel.save()

        #expect(viewModel.saveProblem != nil)
        #expect(viewModel.draft.notes == "Mine")
    }
}
