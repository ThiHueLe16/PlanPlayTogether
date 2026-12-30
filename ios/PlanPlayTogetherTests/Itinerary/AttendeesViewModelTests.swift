import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct AttendeesViewModelTests {
    private final class Saved {
        var events: [EventDetail] = []
    }

    private func makeViewModel(
        event: EventDetail = ItineraryFixtures.tramDetail,
        repository: MockItineraryRepository? = nil,
        saved: Saved = Saved()
    ) -> AttendeesViewModel {
        let repository = repository ?? MockItineraryRepository(onEvent: { _ throws(APIError) in event })
        return AttendeesViewModel(
            event: event, context: ItineraryFixtures.context, repository: repository,
            onSaved: { saved.events.append($0) })
    }

    @Test func startsWithWhoIsGoingNow() async {
        let viewModel = makeViewModel()
        await viewModel.load()

        #expect(!viewModel.isEveryone)
        #expect(viewModel.isGoing(ItineraryFixtures.members[0]))
        #expect(!viewModel.isGoing(ItineraryFixtures.members[2]))
        #expect(!viewModel.hasChanges)
    }

    @Test func savesThePickedPeople() async {
        let repository = MockItineraryRepository(onEvent: { _ throws(APIError) in ItineraryFixtures.tramDetail })
        let saved = Saved()
        let viewModel = makeViewModel(repository: repository, saved: saved)
        await viewModel.load()

        viewModel.toggle(ItineraryFixtures.members[2])
        #expect(viewModel.hasChanges)
        await viewModel.save()

        #expect(repository.calls.attendees == [.only(["u-anna", "u-ben", "u-maya"])])
        #expect(saved.events == [ItineraryFixtures.tramDetail])
    }

    @Test func everyoneIsSentAsEveryone() async {
        let repository = MockItineraryRepository(onEvent: { _ throws(APIError) in ItineraryFixtures.tramDetail })
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()

        viewModel.setEveryone(true)
        await viewModel.save()

        #expect(repository.calls.attendees == [.everyone])
    }

    @Test func peopleWhoLeftAreTakenOffWhenSaving() async {
        let former = UserSummary(id: "u-gone", displayName: "Gone", isFormerMember: true)
        let event = ItineraryTestData.dinner(everyoneGoing: false, attendees: [ItineraryFixtures.ben, former])
        let repository = MockItineraryRepository(onEvent: { _ throws(APIError) in event })
        let viewModel = makeViewModel(event: event, repository: repository)
        await viewModel.load()

        #expect(viewModel.formerAttendees == [former])
        #expect(viewModel.hasChanges)   // saving now drops them
        await viewModel.save()

        #expect(repository.calls.attendees == [.only(["u-ben"])])
    }

    @Test func someoneWhoLeftMeanwhileIsDroppedAndExplained() async {
        let calls = CallCounter()
        let repository = MockItineraryRepository(
            onMembers: { () throws(APIError) in
                calls.increment()
                return calls.value == 1 ? ItineraryFixtures.members : Array(ItineraryFixtures.members.prefix(2))
            },
            onEvent: { _ throws(APIError) in ItineraryFixtures.tramDetail },
            onAttendees: { _ throws(APIError) in throw ServerErrors.make(.participantNotMember, status: 422) })
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()

        viewModel.toggle(ItineraryFixtures.members[2])
        await viewModel.save()

        #expect(viewModel.saveProblem != nil)
        #expect(!viewModel.isGoing(ItineraryFixtures.members[2]))
    }

    @Test func theSheetStartsFromTheNewestListUnlessTouched() async {
        let newer = ItineraryTestData.dinner(everyoneGoing: false, attendees: [ItineraryFixtures.maya])
        let viewModel = makeViewModel(repository: MockItineraryRepository(onEvent: { _ throws(APIError) in newer }))

        await viewModel.load()
        #expect(viewModel.isGoing(ItineraryFixtures.members[2]))
        #expect(!viewModel.isGoing(ItineraryFixtures.members[0]))

        viewModel.toggle(ItineraryFixtures.members[0])
        await viewModel.load()
        #expect(viewModel.isGoing(ItineraryFixtures.members[0]))
    }

    @Test func nothingIsSentBeforeTheMembersAreKnown() async {
        let repository = MockItineraryRepository()
        let viewModel = makeViewModel(repository: repository)

        await viewModel.save()

        #expect(repository.calls.attendees.isEmpty)
    }
}
