import Foundation
import Observation

/// Inviting people: create a link and code to share, see the plan's usable invites, withdraw one.
@MainActor
@Observable
final class InvitesViewModel {
    static let maxUsesRange = 1...1000

    let planId: String
    let planTitle: String
    private(set) var invites: AsyncState<[InviteSummary]> = .idle
    /// The invite just created: its link exists only now (the server keeps only a hash of the token).
    private(set) var created: CreatedInvite?
    var duration: InviteDuration = .threeDays
    var limitsUses = false
    var maxUses = 10
    private(set) var isCreating = false
    private(set) var revoking: Set<String> = []
    private(set) var problem: String?

    @ObservationIgnored private let repository: any InvitesRepository
    /// Withdrawn here: a list that was already on its way can't bring them back.
    @ObservationIgnored private var withdrawnIds: Set<String> = []

    init(planId: String, planTitle: String, repository: any InvitesRepository) {
        self.planId = planId
        self.planTitle = planTitle
        self.repository = repository
    }

    func load() async {
        if invites.value == nil { invites = .loading }
        do {
            let loaded = try await repository.invites(planId: planId)
            invites = .loaded(loaded.filter { !withdrawnIds.contains($0.inviteId) })
        } catch {
            guard let presentation = ErrorPresentation(error) else { return }
            if invites.value == nil { invites = .failed(presentation) } else { problem = presentation.message }
        }
    }

    func createInvite() async {
        guard !isCreating else { return }
        isCreating = true
        problem = nil
        defer { isCreating = false }
        let uses = limitsUses ? min(max(maxUses, Self.maxUsesRange.lowerBound), Self.maxUsesRange.upperBound) : nil
        do {
            let invite = try await repository.createInvite(planId: planId, duration: duration, maxUses: uses)
            created = invite
            let summary = InviteSummary(
                inviteId: invite.inviteId, joinCode: invite.joinCode, expiresAt: invite.expiresAt, useCount: 0,
                maxUses: invite.maxUses)
            invites = .loaded([summary] + (invites.value ?? []).filter { $0.inviteId != invite.inviteId })
        } catch {
            problem = ErrorPresentation(error)?.message
        }
    }

    func revoke(_ invite: InviteSummary) async {
        guard !revoking.contains(invite.inviteId) else { return }
        revoking.insert(invite.inviteId)
        problem = nil
        defer { revoking.remove(invite.inviteId) }
        do {
            try await repository.revokeInvite(planId: planId, inviteId: invite.inviteId)
            removeFromList(invite.inviteId)
        } catch {
            switch error.code {
            case .inviteNotFound?:
                removeFromList(invite.inviteId)
            case .forbidden?:
                problem = String(localized: "Only the person who created this invite, or the plan's owner, can withdraw it.")
            default:
                problem = ErrorPresentation(error)?.message
            }
        }
    }

    /// What the share sheet sends: the link, plus the code for typing it in.
    func shareMessage(for invite: CreatedInvite) -> String {
        String(localized: "Join “\(planTitle)” on PlanPlayTogether: \(invite.url.absoluteString) — or enter the code \(invite.joinCode) in the app.")
    }

    private func removeFromList(_ inviteId: String) {
        withdrawnIds.insert(inviteId)
        if created?.inviteId == inviteId { created = nil }
        invites = .loaded((invites.value ?? []).filter { $0.inviteId != inviteId })
    }
}
