import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct DeletedPlansViewModelTests {
    private final class Restored {
        var plans: [PlanDetail] = []
    }

    private func makeViewModel(
        settings: MockPlanSettingsRepository = MockPlanSettingsRepository(), restored: Restored = Restored()
    ) -> DeletedPlansViewModel {
        DeletedPlansViewModel(settings: settings, onRestored: { restored.plans.append($0) })
    }

    @Test func listsTheRestorablePlans() async {
        let viewModel = makeViewModel()

        await viewModel.load()

        #expect(viewModel.state.value == PlanFixtures.deletedPlans)
    }

    @Test func aFailedLoadCanBeRetried() async {
        let calls = CallCounter()
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onDeleted: { () throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw .transport(.notConnectedToInternet) }
            return []
        }))

        await viewModel.load()
        guard case .failed = viewModel.state else { Issue.record("expected a failure"); return }

        await viewModel.load()
        #expect(viewModel.state.value == [])
    }

    @Test func restoringOpensThePlanAndTakesItOffTheList() async {
        let settings = MockPlanSettingsRepository()
        let restored = Restored()
        let viewModel = makeViewModel(settings: settings, restored: restored)
        await viewModel.load()

        await viewModel.restore(PlanFixtures.deletedPlans[0])

        #expect(settings.calls.restores == ["p-old"])
        #expect(restored.plans == [PlanFixtures.lisbonDetail])
        #expect(viewModel.state.value?.map(\.id) == ["p-older"])
        #expect(viewModel.restoringId == nil)
    }

    @Test func aPurgedPlanIsGoneForGood() async {
        let restored = Restored()
        let viewModel = makeViewModel(
            settings: MockPlanSettingsRepository(onRestore: { _ throws(APIError) in
                throw ServerErrors.make(.planPurged, status: 410)
            }),
            restored: restored)
        await viewModel.load()

        await viewModel.restore(PlanFixtures.deletedPlans[0])

        #expect(viewModel.problem != nil)
        #expect(viewModel.state.value?.map(\.id) == ["p-older"])
        #expect(restored.plans.isEmpty)
    }

    @Test func aPlanNoLongerRestorableLeavesTheList() async {
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onRestore: { _ throws(APIError) in
            throw ServerErrors.make(.planNotFound, status: 404)
        }))
        await viewModel.load()

        await viewModel.restore(PlanFixtures.deletedPlans[0])

        #expect(viewModel.problemTitle == "Couldn't restore")
        #expect(viewModel.state.value?.map(\.id) == ["p-older"])
    }

    @Test func aFailedRefreshKeepsTheListAndSaysSo() async {
        let calls = CallCounter()
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onDeleted: { () throws(APIError) in
            calls.increment()
            if calls.value == 2 { throw .transport(.timedOut) }
            return PlanFixtures.deletedPlans
        }))
        await viewModel.load()

        await viewModel.load()

        #expect(viewModel.state.value == PlanFixtures.deletedPlans)
        #expect(viewModel.problemTitle == "Couldn't refresh")
        #expect(viewModel.problem != nil)
    }

    @Test func oneRestoreAtATime() async {
        let gate = Gate()
        let settings = MockPlanSettingsRepository(onRestore: { _ throws(APIError) in
            await gate.pass()
            return PlanFixtures.lisbonDetail
        })
        let viewModel = makeViewModel(settings: settings)
        await viewModel.load()

        let first = Task { await viewModel.restore(PlanFixtures.deletedPlans[0]) }
        await gate.waitUntilReached()
        await viewModel.restore(PlanFixtures.deletedPlans[1])
        gate.open()
        await first.value

        #expect(settings.calls.restores == ["p-old"])
    }

    @Test func aFailedRestoreKeepsThePlanListed() async {
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onRestore: { _ throws(APIError) in
            throw .transport(.timedOut)
        }))
        await viewModel.load()

        await viewModel.restore(PlanFixtures.deletedPlans[0])

        #expect(viewModel.problem != nil)
        #expect(viewModel.state.value?.count == 2)
    }
}
