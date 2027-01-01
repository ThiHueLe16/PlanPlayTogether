import Foundation
import Observation

/// A plan's settings: who's in, and (for the owner) removing people and handing the plan over; leaving it.
/// Any member adds guests (people without an account yet); whoever added one, or the owner, renames or removes it.
/// Editing and deleting open their own screens from here.
@MainActor
@Observable
final class PlanSettingsViewModel {
    private(set) var plan: PlanDetail
    private(set) var members: AsyncState<[PlanMember]> = .idle
    /// The change being sent; one at a time.
    private(set) var pending: PlanSettingsAction?
    /// A refusal to show (alert).
    var problem: String?
    /// Leaving or removing was refused over open balances (sheet).
    var balanceBlock: BalanceBlockNotice?

    /// Me, once known: whether I added a guest.
    private(set) var myId: String?

    @ObservationIgnored private let settings: any PlanSettingsRepository
    @ObservationIgnored private let plans: any PlansRepository
    @ObservationIgnored private let currentUser: (any CurrentUserProvider)?
    @ObservationIgnored private let onChanged: @MainActor (PlanDetail) -> Void
    @ObservationIgnored private let onExit: @MainActor (PlanExit) -> Void
    /// Bumped by every plan reload: an older answer that arrives later is dropped.
    @ObservationIgnored private var reloadGeneration = 0
    /// Bumped by every members load and local change: an older list that arrives later is dropped.
    @ObservationIgnored private var membersGeneration = 0

    /// - Parameters:
    ///   - onChanged: a fresher plan (after an edit, a transfer or a removal) for the screens below.
    ///   - onExit: I'm out of the plan (left it, or it's gone).
    init(
        plan: PlanDetail,
        settings: any PlanSettingsRepository,
        plans: any PlansRepository,
        currentUser: (any CurrentUserProvider)? = nil,
        onChanged: @escaping @MainActor (PlanDetail) -> Void,
        onExit: @escaping @MainActor (PlanExit) -> Void
    ) {
        self.plan = plan
        self.settings = settings
        self.plans = plans
        self.currentUser = currentUser
        self.onChanged = onChanged
        self.onExit = onExit
    }

    var isOwner: Bool { plan.myRole == .owner }
    /// No one else with an account: guests can't keep the plan, so leaving deletes it (contract §6).
    var isLastMember: Bool {
        guard let members = members.value else { return plan.memberCount <= 1 }
        return members.filter { $0.status == .active && !$0.user.isGuest }.count <= 1
    }
    /// The owner of a plan with others in it hands it over before leaving.
    var mustTransferBeforeLeaving: Bool { isOwner && !isLastMember }
    var isBusy: Bool { pending != nil }

    /// The people the owner can remove or hand the plan to: everyone else with an account (guests have their own
    /// actions).
    var otherMembers: [PlanMember] {
        guard isOwner else { return [] }
        return (members.value ?? []).filter { $0.role != .owner && !$0.user.isGuest }
    }

    /// Whoever added the guest, or the owner.
    func canManage(_ member: PlanMember) -> Bool {
        member.user.isGuest && (isOwner || (myId != nil && member.addedBy == myId))
    }

    /// What leaving does, for the confirmation.
    var leaveImpact: String {
        guard isLastMember else {
            return String(localized: "You'll lose access to the itinerary, chat and expenses. An invite brings you back.")
        }
        let hasGuests = (members.value ?? []).contains { $0.status == .active && $0.user.isGuest }
        return hasGuests
            ? String(localized: "Only guests are left, so leaving deletes \u{201C}\(plan.title)\u{201D} with its guests. You can restore it from Recently deleted for 30 days.")
            : String(localized: "You're the last member, so leaving deletes \u{201C}\(plan.title)\u{201D}. You can restore it from Recently deleted for 30 days.")
    }

    func load() async {
        async let membersDone: Void = loadMembers()
        async let planDone: Void = reloadPlan()
        _ = await (membersDone, planDone)
    }

    func loadMembers() async {
        membersGeneration += 1
        let generation = membersGeneration
        if members.value == nil { members = .loading }
        if myId == nil { myId = try? await currentUser?.userId() }
        do {
            let loaded = try await plans.members(planId: plan.id)
            guard generation == membersGeneration else { return }
            members = .loaded(loaded)
        } catch {
            guard generation == membersGeneration else { return }
            if isGone(error) { return onExit(.left) }
            guard members.value == nil, let presentation = ErrorPresentation(error) else { return }
            members = .failed(presentation)
        }
    }

    /// Fresh numbers before asking to leave: whether I'm the last one decides what the dialog says.
    func refreshPlan() async {
        await reloadPlan()
    }

    /// A newer plan from the edit form.
    func apply(_ updated: PlanDetail) {
        reloadGeneration += 1
        plan = updated
        onChanged(updated)
    }

    /// The plan was deleted from its delete screen (`purgeAfter` unknown when the answer was lost).
    func didDelete(purgeAfter: Date?) {
        onExit(.deleted(title: plan.title, purgeAfter: purgeAfter))
    }

    // MARK: Changes

    func leave() async {
        guard !isBusy else { return }
        pending = .leave
        defer { pending = nil }
        do {
            try await settings.leavePlan(id: plan.id)
            onExit(await exitAfterLeaving())
        } catch {
            switch error.code {
            case .memberHasOpenBalance:
                showBalanceBlock(error, isAboutMe: true, title: String(localized: "Settle up before leaving"),
                                 message: String(localized: "Everything you owe or are owed in this plan must be settled, and no payment may still wait for confirmation."))
            case .ownerMustTransfer:
                problem = String(localized: "Make someone else the owner first, then leave.")
                await reloadPlan()
            case .notPlanMember, .planNotFound:
                // Already out: an earlier try went through (and, as the last member, deleted the plan).
                onExit(await exitAfterLeaving())
            default:
                problem = ErrorPresentation(error)?.message
            }
        }
    }

    func remove(_ member: PlanMember) async {
        guard !isBusy else { return }
        pending = .remove(userId: member.id)
        defer { pending = nil }
        do {
            try await settings.removeMember(planId: plan.id, userId: member.id)
            dropMember(member.id)
            await reloadPlan()
        } catch {
            switch error.code {
            case .memberHasOpenBalance:
                showBalanceBlock(error, isAboutMe: false, title: String(localized: "\(member.user.name) has open balances"),
                                 message: String(localized: "Their balances in this plan must be settled before they can be removed."))
            case .userNotFound:
                // Already gone (they left, or an earlier try went through).
                dropMember(member.id)
                await reloadPlan()
            case .forbidden:
                problem = String(localized: "Only the plan's owner can remove members.")
                await reloadPlan()
            default:
                if isGone(error) { return onExit(.left) }
                problem = ErrorPresentation(error)?.message
            }
        }
    }

    func transferOwnership(to member: PlanMember) async {
        guard !isBusy else { return }
        pending = .transfer(userId: member.id)
        defer { pending = nil }
        do {
            try await settings.transferOwnership(planId: plan.id, newOwnerId: member.id)
            await load()
        } catch {
            switch error.code {
            case .validationFailed:
                problem = String(localized: "\(member.user.name) is no longer a member, so they can't become the owner.")
                await load()
            case .forbidden:
                problem = String(localized: "Only the plan's owner can hand it over.")
                await reloadPlan()
            default:
                if isGone(error) { return onExit(.left) }
                problem = ErrorPresentation(error)?.message
            }
        }
    }

    // MARK: Guests

    /// - Returns: a problem to show in the name sheet, or `nil` when the guest was added.
    func addGuest(named name: String) async -> String? {
        guard !isBusy else { return nil }
        pending = .addGuest
        defer { pending = nil }
        do {
            let guest = try await settings.addGuest(planId: plan.id, displayName: name.trimmingCharacters(in: .whitespacesAndNewlines))
            if let current = members.value {
                membersGeneration += 1
                members = .loaded(current + [guest])
            } else {
                await loadMembers()   // the list wasn't there (still loading or failed): fetch it with the guest
            }
            await reloadPlan()
            return nil
        } catch {
            if isGone(error) { onExit(.left); return nil }
            return GuestNameProblem.message(for: error)
        }
    }

    /// - Returns: a problem to show in the name sheet, or `nil` when renamed.
    func rename(_ guest: PlanMember, to name: String) async -> String? {
        guard !isBusy else { return nil }
        pending = .renameGuest(userId: guest.id)
        defer { pending = nil }
        do {
            let renamed = try await settings.renameGuest(
                planId: plan.id, guestId: guest.id, displayName: name.trimmingCharacters(in: .whitespacesAndNewlines))
            membersGeneration += 1
            members = .loaded((members.value ?? []).map { $0.id == renamed.id ? renamed : $0 })
            return nil
        } catch {
            switch error.code {
            case .userNotFound:
                dropMember(guest.id)
                await reloadPlan()
                return String(localized: "\(guest.user.name) is no longer in this plan.")
            case .forbidden:
                return String(localized: "Only whoever added \(guest.user.name), or the plan's owner, can rename them.")
            default:
                if isGone(error) { onExit(.left); return nil }
                return GuestNameProblem.message(for: error)
            }
        }
    }

    func removeGuest(_ guest: PlanMember) async {
        guard !isBusy else { return }
        pending = .removeGuest(userId: guest.id)
        defer { pending = nil }
        do {
            try await settings.removeGuest(planId: plan.id, guestId: guest.id)
            dropMember(guest.id)
            await reloadPlan()
        } catch {
            switch error.code {
            case .guestInUse:
                let count = error.serverError?.details?["expenseCount"]?.int64Value ?? 0
                problem = count == 1
                    ? String(localized: "\(guest.user.name) is in an expense. Take them out of it first.")
                    : String(localized: "\(guest.user.name) is in \(count) expenses. Take them out of those first.")
            case .userNotFound:
                dropMember(guest.id)
                await reloadPlan()
            case .forbidden:
                problem = String(localized: "Only whoever added \(guest.user.name), or the plan's owner, can remove them.")
            default:
                if isGone(error) { return onExit(.left) }
                problem = ErrorPresentation(error)?.message
            }
        }
    }

    // MARK: Private

    /// Whether my leaving deleted the plan, from the server: the member count shown may be out of date, and the
    /// leave answers `204` either way. A plan I deleted by leaving is among the ones I can restore.
    private func exitAfterLeaving() async -> PlanExit {
        guard let deleted = try? await settings.deletedPlans() else {
            return isLastMember ? .deleted(title: plan.title, purgeAfter: nil) : .left
        }
        guard let mine = deleted.first(where: { $0.id == plan.id }) else { return .left }
        return .deleted(title: mine.title, purgeAfter: mine.purgeAfter)
    }

    private func reloadPlan() async {
        reloadGeneration += 1
        let generation = reloadGeneration
        do {
            let fresh = try await plans.plan(id: plan.id)
            guard generation == reloadGeneration else { return }
            plan = fresh
            onChanged(fresh)
        } catch {
            if isGone(error) { onExit(.left) }
            // Otherwise the plan shown stays; the next change or pull-to-refresh tries again.
        }
    }

    private func dropMember(_ userId: String) {
        membersGeneration += 1
        guard let current = members.value else { return }
        members = .loaded(current.filter { $0.id != userId })
    }

    private func showBalanceBlock(_ error: APIError, isAboutMe: Bool, title: String, message: String) {
        let blocks = MemberBalanceBlock.blocks(in: error)
        balanceBlock = BalanceBlockNotice(
            title: title, message: blocks.isEmpty ? (error.serverError?.message ?? message) : message, blocks: blocks,
            isAboutMe: isAboutMe)
    }

    private func isGone(_ error: APIError) -> Bool {
        [.notPlanMember, .planNotFound, .planPurged].contains(error.code)
    }
}
