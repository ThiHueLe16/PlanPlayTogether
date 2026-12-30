import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct JoinPlanViewModelTests {
    private let joined = CreatedPlans()

    private func makeViewModel(_ repository: MockInvitesRepository, reference: InviteReference? = nil) -> JoinPlanViewModel {
        let joined = joined
        return JoinPlanViewModel(repository: repository, reference: reference, onJoined: { joined.add($0) })
    }

    @Test func aCodeShowsThePlanThenJoinsIt() async {
        let repository = MockInvitesRepository()
        let viewModel = makeViewModel(repository)
        viewModel.input = "k7q2-m9xd"

        #expect(viewModel.canLookUp)
        await viewModel.lookUp()
        #expect(viewModel.phase == .found(PlanFixtures.invitePreview))
        #expect(joined.plans.isEmpty)

        await viewModel.join()

        #expect(repository.calls.previews.map(\.value) == ["K7Q2M9XD"])
        #expect(repository.calls.accepts.map(\.value) == ["K7Q2M9XD"])
        #expect(joined.plans == [PlanFixtures.lisbonDetail])
    }

    @Test func anOpenedLinkIsLookedUpWithoutTyping() async throws {
        let reference = try #require(InviteReference(url: URL(string: "https://ppt.app/i/Abc_def-0123456789xyz")!))
        let repository = MockInvitesRepository()
        let viewModel = makeViewModel(repository, reference: reference)

        #expect(viewModel.startsWithLink)
        await viewModel.lookUp()

        #expect(repository.calls.previews == [reference])
    }

    @Test func somethingThatIsNoCodeNeverReachesTheServer() async {
        let repository = MockInvitesRepository()
        let viewModel = makeViewModel(repository)
        viewModel.input = "hello"

        #expect(!viewModel.canLookUp)
        await viewModel.lookUp()

        #expect(repository.calls.previews.isEmpty)
        #expect(viewModel.problem != nil)
    }

    @Test(arguments: [
        (APIErrorCode.inviteNotFound, 404), (.inviteExpired, 410), (.inviteRevoked, 410), (.inviteNotValidForUser, 403),
    ])
    func refusedInvitesExplainAndAllowAnotherCode(_ code: APIErrorCode, _ status: Int) async {
        let viewModel = makeViewModel(MockInvitesRepository(onPreview: { _ throws(APIError) in
            throw ServerErrors.make(code, status: status)
        }))
        viewModel.input = "K7Q2M9XD"

        await viewModel.lookUp()

        #expect(viewModel.phase == .entering)
        #expect(viewModel.problem != nil)
        viewModel.input = "P4ZW8NRT"
        #expect(viewModel.problem == nil)
        #expect(viewModel.canLookUp)
    }

    @Test func tooManyGuessesSaysHowLongToWait() async throws {
        let viewModel = makeViewModel(MockInvitesRepository(onPreview: { _ throws(APIError) in
            throw ServerErrors.make(.rateLimited, status: 429, retryAfter: 1800)
        }))
        viewModel.input = "K7Q2M9XD"

        await viewModel.lookUp()

        #expect(try #require(viewModel.problem).contains(WaitTime.text(seconds: 1800)))
    }

    @Test func aFailedJoinKeepsThePreview() async {
        let viewModel = makeViewModel(MockInvitesRepository(onAccept: { _ throws(APIError) in
            throw ServerErrors.make(.inviteExpired, status: 410)
        }))
        viewModel.input = "K7Q2M9XD"
        await viewModel.lookUp()

        await viewModel.join()

        #expect(viewModel.phase == .found(PlanFixtures.invitePreview))
        #expect(viewModel.problem != nil)
        #expect(joined.plans.isEmpty)
        viewModel.startOver()
        #expect(viewModel.phase == .entering)
    }

    @Test func aDoubleTapJoinsOnce() async {
        let gate = Gate()
        let repository = MockInvitesRepository(onAccept: { _ throws(APIError) in
            await gate.pass()
            return PlanFixtures.lisbonDetail
        })
        let viewModel = makeViewModel(repository)
        viewModel.input = "K7Q2M9XD"
        await viewModel.lookUp()

        let first = Task { await viewModel.join() }
        await gate.waitUntilReached()
        await viewModel.join()
        gate.open()
        await first.value

        #expect(repository.calls.accepts.count == 1)
    }
}
