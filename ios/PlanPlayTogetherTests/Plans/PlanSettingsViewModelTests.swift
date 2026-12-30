import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct PlanSettingsViewModelTests {
    private final class Outcome {
        var changed: [PlanDetail] = []
        var exits: [PlanExit] = []
    }

    private func makeViewModel(
        plan: PlanDetail = PlanFixtures.lisbonDetail,
        settings: MockPlanSettingsRepository = MockPlanSettingsRepository(),
        plans: MockPlansRepository = MockPlansRepository(),
        outcome: Outcome = Outcome()
    ) -> PlanSettingsViewModel {
        PlanSettingsViewModel(
            plan: plan, settings: settings, plans: plans,
            onChanged: { outcome.changed.append($0) }, onExit: { outcome.exits.append($0) })
    }

    private var ben: PlanMember { PlanFixtures.members[1] }

    @Test func theOwnerSeesEveryoneElseAndMustHandOverBeforeLeaving() async {
        let viewModel = makeViewModel()
        await viewModel.load()

        #expect(viewModel.isOwner)
        #expect(viewModel.otherMembers.map(\.id) == ["u-ben", "u-maya", "u-new"])
        #expect(viewModel.mustTransferBeforeLeaving)
    }

    @Test func aMemberManagesNoOne() async {
        let member = PlanSettingsFixtures.plan(myRole: .member)
        let viewModel = makeViewModel(
            plan: member, plans: MockPlansRepository(onPlan: { _ throws(APIError) in member }))
        await viewModel.load()

        #expect(viewModel.otherMembers.isEmpty)
        #expect(!viewModel.mustTransferBeforeLeaving)
    }

    @Test func leavingExitsThePlan() async {
        let settings = MockPlanSettingsRepository()
        let outcome = Outcome()
        let viewModel = makeViewModel(plan: PlanSettingsFixtures.plan(myRole: .member), settings: settings, outcome: outcome)

        await viewModel.leave()

        #expect(settings.calls.leaves == 1)
        #expect(outcome.exits == [.left])
        #expect(viewModel.pending == nil)
    }

    nonisolated private static let lisbonDeleted = DeletedPlan(
        id: PlanFixtures.lisbonDetail.id, title: PlanFixtures.lisbonDetail.title,
        deletedAt: MockPlanSettingsRepository.deletion.deletedAt,
        purgeAfter: MockPlanSettingsRepository.deletion.purgeAfter)

    @Test func theLastMemberLeavingDeletesThePlanAndIsToldUntilWhen() async {
        let outcome = Outcome()
        let viewModel = makeViewModel(
            plan: PlanSettingsFixtures.plan(memberCount: 1),
            settings: MockPlanSettingsRepository(onDeleted: { () throws(APIError) in [Self.lisbonDeleted] }),
            outcome: outcome)
        #expect(!viewModel.mustTransferBeforeLeaving)
        #expect(viewModel.leaveImpact.contains("30 days"))

        await viewModel.leave()

        #expect(outcome.exits == [.deleted(
            title: PlanFixtures.lisbonDetail.title, purgeAfter: MockPlanSettingsRepository.deletion.purgeAfter)])
    }

    @Test func theServerNotTheStaleCountSaysWhetherLeavingDeletedThePlan() async {
        // Shown as the last member, but someone joined meanwhile: the plan carries on.
        let joined = Outcome()
        let stillOpen = makeViewModel(plan: PlanSettingsFixtures.plan(memberCount: 1), outcome: joined)
        await stillOpen.leave()
        #expect(joined.exits == [.left])

        // Shown with others, but they all left meanwhile: my leave deleted it.
        let alone = Outcome()
        let deleted = makeViewModel(
            plan: PlanSettingsFixtures.plan(memberCount: 3, myRole: .member),
            settings: MockPlanSettingsRepository(onDeleted: { () throws(APIError) in [Self.lisbonDeleted] }),
            outcome: alone)
        await deleted.leave()
        guard case .deleted = alone.exits.first else { Issue.record("expected a deletion"); return }
    }

    @Test func withoutTheServersListTheCountDecides() async {
        let outcome = Outcome()
        let viewModel = makeViewModel(
            plan: PlanSettingsFixtures.plan(memberCount: 1),
            settings: MockPlanSettingsRepository(onDeleted: { () throws(APIError) in throw .transport(.timedOut) }),
            outcome: outcome)

        await viewModel.leave()

        #expect(outcome.exits == [.deleted(title: PlanFixtures.lisbonDetail.title, purgeAfter: nil)])
    }

    @Test func aRefreshBeforeLeavingCatchesNewcomers() async {
        let viewModel = makeViewModel(
            plan: PlanSettingsFixtures.plan(memberCount: 1),
            plans: MockPlansRepository(onPlan: { _ throws(APIError) in PlanSettingsFixtures.plan(memberCount: 2) }))
        #expect(!viewModel.mustTransferBeforeLeaving)

        await viewModel.refreshPlan()

        #expect(viewModel.mustTransferBeforeLeaving)
    }

    @Test func aStaleMembersListCantBringBackSomeoneRemoved() async {
        let gate = Gate()
        let calls = CallCounter()
        let plans = MockPlansRepository(onMembers: { _ throws(APIError) in
            calls.increment()
            if calls.value == 2 { await gate.pass() }
            return PlanFixtures.members
        })
        let viewModel = makeViewModel(plans: plans)
        await viewModel.loadMembers()

        let refresh = Task { await viewModel.loadMembers() }
        await gate.waitUntilReached()
        await viewModel.remove(ben)
        gate.open()
        await refresh.value

        #expect(viewModel.members.value?.contains { $0.id == "u-ben" } == false)
    }

    @Test func refusalsForANonOwnerAreExplained() async {
        let forbidden = MockPlanSettingsRepository(
            onRemove: { _ throws(APIError) in throw ServerErrors.make(.forbidden, status: 403) },
            onTransfer: { _ throws(APIError) in throw ServerErrors.make(.forbidden, status: 403) })
        let viewModel = makeViewModel(settings: forbidden)
        await viewModel.loadMembers()

        await viewModel.remove(ben)
        #expect(viewModel.problem != nil)
        viewModel.problem = nil
        await viewModel.transferOwnership(to: ben)
        #expect(viewModel.problem != nil)
        #expect(viewModel.members.value?.contains { $0.id == "u-ben" } == true)
    }

    @Test func anOlderReloadCantOverwriteAnEdit() async {
        let gate = Gate()
        let edited = PlanSettingsFixtures.plan(title: "Edited", version: 4)
        let viewModel = makeViewModel(plans: MockPlansRepository(onPlan: { _ throws(APIError) in
            await gate.pass()
            return PlanFixtures.lisbonDetail
        }))

        let refresh = Task { await viewModel.refreshPlan() }
        await gate.waitUntilReached()
        viewModel.apply(edited)
        gate.open()
        await refresh.value

        #expect(viewModel.plan == edited)
    }

    @Test func openBalancesBlockLeavingAndAreListed() async {
        let outcome = Outcome()
        let viewModel = makeViewModel(
            plan: PlanSettingsFixtures.plan(myRole: .member),
            settings: MockPlanSettingsRepository(onLeave: { _ throws(APIError) in throw PlanSettingsFixtures.openBalance }),
            outcome: outcome)

        await viewModel.leave()

        let notice = viewModel.balanceBlock
        #expect(notice?.isAboutMe == true)
        #expect(notice?.blocks.map(\.with.id) == ["u-ben", "u-maya"])
        #expect(notice?.blocks.last?.pendingSettlementId == "s-1")
        #expect(outcome.exits.isEmpty)
    }

    @Test func anOwnerWhoMustTransferIsToldSo() async {
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onLeave: { _ throws(APIError) in
            throw ServerErrors.make(.ownerMustTransfer, status: 409)
        }))

        await viewModel.leave()

        #expect(viewModel.problem != nil)
    }

    @Test func aLeaveWhoseAnswerWasLostCountsAsLeft() async {
        let outcome = Outcome()
        let viewModel = makeViewModel(
            plan: PlanSettingsFixtures.plan(myRole: .member),
            settings: MockPlanSettingsRepository(onLeave: { _ throws(APIError) in
                throw ServerErrors.make(.notPlanMember, status: 403)
            }),
            outcome: outcome)

        await viewModel.leave()

        #expect(outcome.exits == [.left])
    }

    @Test func removingAMemberDropsThemAndRefreshesThePlan() async {
        let fewer = PlanSettingsFixtures.plan(memberCount: 4, version: 3)
        let calls = CallCounter()
        let plans = MockPlansRepository(onPlan: { _ throws(APIError) in
            calls.increment()
            return fewer
        })
        let settings = MockPlanSettingsRepository()
        let outcome = Outcome()
        let viewModel = makeViewModel(settings: settings, plans: plans, outcome: outcome)
        await viewModel.loadMembers()

        await viewModel.remove(ben)

        #expect(settings.calls.removals == ["u-ben"])
        #expect(viewModel.members.value?.contains { $0.id == "u-ben" } == false)
        #expect(viewModel.plan.memberCount == 4)
        #expect(outcome.changed == [fewer])
    }

    @Test func aMemberWithOpenBalancesCantBeRemoved() async {
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onRemove: { _ throws(APIError) in
            throw PlanSettingsFixtures.openBalance
        }))
        await viewModel.loadMembers()

        await viewModel.remove(ben)

        #expect(viewModel.balanceBlock?.isAboutMe == false)
        #expect(viewModel.members.value?.contains { $0.id == "u-ben" } == true)
    }

    @Test func someoneAlreadyGoneIsDroppedToo() async {
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onRemove: { _ throws(APIError) in
            throw ServerErrors.make(.userNotFound, status: 404)
        }))
        await viewModel.loadMembers()

        await viewModel.remove(ben)

        #expect(viewModel.members.value?.contains { $0.id == "u-ben" } == false)
        #expect(viewModel.problem == nil)
    }

    @Test func handingThePlanOverReloadsItAsAMember() async {
        let handedOver = PlanSettingsFixtures.plan(myRole: .member)
        let settings = MockPlanSettingsRepository()
        let outcome = Outcome()
        let viewModel = makeViewModel(
            settings: settings, plans: MockPlansRepository(onPlan: { _ throws(APIError) in handedOver }),
            outcome: outcome)

        await viewModel.transferOwnership(to: ben)

        #expect(settings.calls.transfers == ["u-ben"])
        #expect(!viewModel.isOwner)
        #expect(outcome.changed == [handedOver])
    }

    @Test func aTransferToSomeoneWhoLeftIsExplained() async {
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onTransfer: { _ throws(APIError) in
            throw ServerErrors.invalidField("newOwnerId")
        }))

        await viewModel.transferOwnership(to: ben)

        #expect(viewModel.problem?.contains(ben.user.name) == true)
    }

    @Test func oneChangeAtATime() async {
        let gate = Gate()
        let settings = MockPlanSettingsRepository(onRemove: { _ throws(APIError) in await gate.pass() })
        let viewModel = makeViewModel(settings: settings)
        await viewModel.loadMembers()

        let removal = Task { await viewModel.remove(ben) }
        await gate.waitUntilReached()
        #expect(viewModel.pending == .remove(userId: "u-ben"))
        await viewModel.leave()
        await viewModel.transferOwnership(to: ben)
        gate.open()
        await removal.value

        #expect(settings.calls.leaves == 0)
        #expect(settings.calls.transfers.isEmpty)
        #expect(viewModel.pending == nil)
    }

    @Test func aPlanThatIsGoneExitsItsSettings() async {
        let outcome = Outcome()
        let viewModel = makeViewModel(
            plans: MockPlansRepository(
                onPlan: { _ throws(APIError) in throw ServerErrors.make(.planNotFound, status: 404) },
                onMembers: { _ throws(APIError) in PlanFixtures.members }),
            outcome: outcome)

        await viewModel.load()

        #expect(outcome.exits == [.left])
    }

    @Test func deletingExitsWithTheRestoreDeadline() {
        let outcome = Outcome()
        let viewModel = makeViewModel(outcome: outcome)

        viewModel.didDelete(purgeAfter: MockPlanSettingsRepository.deletion.purgeAfter)

        #expect(outcome.exits == [.deleted(
            title: PlanFixtures.lisbonDetail.title, purgeAfter: MockPlanSettingsRepository.deletion.purgeAfter)])
    }
}
