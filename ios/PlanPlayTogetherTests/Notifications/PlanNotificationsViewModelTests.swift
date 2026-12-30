import Testing
@testable import PlanPlayTogether

@MainActor
struct PlanNotificationsViewModelTests {
    @Test func loadsWhetherThePlanIsMuted() async {
        let repository = MockNotificationsRepository(onSettings: { PlanNotificationSettings(muted: true) })
        let viewModel = PlanNotificationsViewModel(planId: "p-1", repository: repository)

        await viewModel.load()

        #expect(viewModel.state == .loaded(true))
        #expect(repository.log == [.settings("p-1")])
    }

    @Test func aFailedLoadOffersARetry() async {
        let repository = MockNotificationsRepository(onSettings: { () throws(APIError) in
            throw .transport(.notConnectedToInternet)
        })
        let viewModel = PlanNotificationsViewModel(planId: "p-1", repository: repository)

        await viewModel.load()

        guard case .failed(let error) = viewModel.state else {
            Issue.record("expected failed, got \(viewModel.state)")
            return
        }
        #expect(error.canRetry)
    }

    @Test func mutingSaves() async {
        let repository = MockNotificationsRepository()
        let viewModel = PlanNotificationsViewModel(planId: "p-1", repository: repository)
        await viewModel.load()

        await viewModel.setMuted(true)

        #expect(viewModel.state == .loaded(true))
        #expect(repository.log == [.settings("p-1"), .setMuted("p-1", true)])
        #expect(!viewModel.isSaving)
    }

    @Test func aRefusedChangeIsPutBack() async {
        let repository = MockNotificationsRepository(onMute: { _ throws(APIError) in
            throw ServerErrors.make(.notPlanMember, status: 403)
        })
        let viewModel = PlanNotificationsViewModel(planId: "p-1", repository: repository)
        await viewModel.load()

        await viewModel.setMuted(true)

        #expect(viewModel.state == .loaded(false))
        #expect(viewModel.problem != nil)
    }

    @Test func theSameValueIsNotSentAgain() async {
        let repository = MockNotificationsRepository()
        let viewModel = PlanNotificationsViewModel(planId: "p-1", repository: repository)
        await viewModel.load()

        await viewModel.setMuted(false)

        #expect(repository.log == [.settings("p-1")])
    }

    @Test func aChangeBeingSavedWinsOverALoadThatEndsLater() async {
        let gate = Gate()
        let repository = MockNotificationsRepository(onMute: { muted in
            await gate.pass()
            return PlanNotificationSettings(muted: muted)
        })
        let viewModel = PlanNotificationsViewModel(planId: "p-1", repository: repository)
        await viewModel.load()

        let saving = Task { await viewModel.setMuted(true) }
        await gate.waitUntilReached()
        await viewModel.load()   // answers "not muted": read before the change landed
        #expect(viewModel.state == .loaded(true))

        gate.open()
        await saving.value
        #expect(viewModel.state == .loaded(true))
    }
}
