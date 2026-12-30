import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct PlanDetailViewModelTests {
    @Test func loadsThePlanAndItsMembersAndRefreshesTheListRow() async {
        var loaded: [PlanDetail] = []
        let viewModel = PlanDetailViewModel(
            planId: "p-1", repository: MockPlansRepository(), onLoaded: { loaded.append($0) })

        await viewModel.load()

        #expect(viewModel.detail.value == PlanFixtures.lisbonDetail)
        #expect(viewModel.members.value == PlanFixtures.members)
        #expect(loaded == [PlanFixtures.lisbonDetail])
    }

    @Test func aPreloadedPlanShowsAtOnceAndSurvivesAFailedRefresh() async {
        let viewModel = PlanDetailViewModel(
            planId: "p-1", preloaded: PlanFixtures.lisbonDetail,
            repository: MockPlansRepository(onPlan: { _ throws(APIError) in throw .transport(.timedOut) }))
        #expect(viewModel.detail.value == PlanFixtures.lisbonDetail)

        await viewModel.load()

        #expect(viewModel.detail.value == PlanFixtures.lisbonDetail)
    }

    @Test func aPlanThatIsGoneSaysSoAndLeavesTheList() async {
        var gone: [String] = []
        let viewModel = PlanDetailViewModel(
            planId: "p-1", preloaded: PlanFixtures.lisbonDetail,
            repository: MockPlansRepository(onPlan: { _ throws(APIError) in
                throw ServerErrors.make(.notPlanMember, status: 403)
            }),
            onUnavailable: { gone.append($0) })

        await viewModel.load()

        guard case .failed(let error) = viewModel.detail else { Issue.record("expected a failure"); return }
        #expect(!error.canRetry)
        #expect(gone == ["p-1"])
    }

    @Test func failedMembersCanBeRetriedAlone() async {
        let calls = CallCounter()
        let repository = MockPlansRepository(onMembers: { _ throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw .transport(.timedOut) }
            return PlanFixtures.members
        })
        let viewModel = PlanDetailViewModel(planId: "p-1", repository: repository)

        await viewModel.load()
        guard case .failed = viewModel.members else { Issue.record("expected a failure"); return }
        #expect(viewModel.detail.value != nil)

        await viewModel.loadMembers()
        #expect(viewModel.members.value == PlanFixtures.members)
        #expect(repository.calls.planLoads == 1)
    }
}
