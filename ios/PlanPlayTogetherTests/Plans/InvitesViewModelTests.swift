import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct InvitesViewModelTests {
    private func makeViewModel(_ repository: MockInvitesRepository) -> InvitesViewModel {
        InvitesViewModel(planId: "p-1", planTitle: "Lisbon", repository: repository)
    }

    @Test func loadsTheOpenInvites() async {
        let viewModel = makeViewModel(MockInvitesRepository())

        await viewModel.load()

        #expect(viewModel.invites.value == PlanFixtures.invites)
    }

    @Test func aNewInviteIsSharedAndListedFirst() async throws {
        let repository = MockInvitesRepository()
        let viewModel = makeViewModel(repository)
        await viewModel.load()
        viewModel.duration = .oneWeek

        await viewModel.createInvite()

        let created = try #require(viewModel.created)
        #expect(viewModel.invites.value?.first?.joinCode == created.joinCode)
        #expect(viewModel.invites.value?.count == PlanFixtures.invites.count + 1)
        #expect(repository.calls.created.map(\.duration) == [.oneWeek])
        #expect(repository.calls.created.first?.maxUses == nil)
        let message = viewModel.shareMessage(for: created)
        #expect(message.contains(created.url.absoluteString))
        #expect(message.contains(created.joinCode))
        #expect(message.contains("Lisbon"))
    }

    @Test func aUseLimitIsSentOnlyWhenChosenAndKeptInRange() async {
        let repository = MockInvitesRepository()
        let viewModel = makeViewModel(repository)

        viewModel.limitsUses = true
        viewModel.maxUses = 5_000
        await viewModel.createInvite()

        #expect(repository.calls.created.first?.maxUses == 1000)
    }

    @Test func withdrawingRemovesTheInvite() async {
        let repository = MockInvitesRepository()
        let viewModel = makeViewModel(repository)
        await viewModel.load()

        await viewModel.revoke(PlanFixtures.invites[0])

        #expect(repository.calls.revoked == ["i-1"])
        #expect(viewModel.invites.value == [PlanFixtures.invites[1]])
    }

    @Test func aWithdrawnInviteDoesNotComeBackWithAnOlderList() async {
        let viewModel = makeViewModel(MockInvitesRepository())
        await viewModel.load()

        await viewModel.revoke(PlanFixtures.invites[0])
        await viewModel.load() // the server's list may still have it for a moment

        #expect(viewModel.invites.value == [PlanFixtures.invites[1]])
    }

    @Test func someoneElsesInviteExplainsWhoMayWithdrawIt() async {
        let viewModel = makeViewModel(MockInvitesRepository(onRevoke: { _ throws(APIError) in
            throw ServerErrors.make(.forbidden, status: 403)
        }))
        await viewModel.load()

        await viewModel.revoke(PlanFixtures.invites[0])

        #expect(viewModel.problem?.contains("owner") == true)
        #expect(viewModel.invites.value == PlanFixtures.invites)
    }

    @Test func anInviteThatIsAlreadyGoneIsRemovedQuietly() async {
        let viewModel = makeViewModel(MockInvitesRepository(onRevoke: { _ throws(APIError) in
            throw ServerErrors.make(.inviteNotFound, status: 404)
        }))
        await viewModel.load()

        await viewModel.revoke(PlanFixtures.invites[0])

        #expect(viewModel.problem == nil)
        #expect(viewModel.invites.value == [PlanFixtures.invites[1]])
    }
}
