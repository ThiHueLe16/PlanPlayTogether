import Foundation

/// For previews: fixed invites, instant answers.
struct PreviewInvitesRepository: InvitesRepository {
    func createInvite(planId: String, duration: InviteDuration, maxUses: Int?) async throws(APIError) -> CreatedInvite {
        CreatedInvite(
            inviteId: "i-new", url: URL(string: "https://ppt.app/i/preview-token-0123456789")!, joinCode: "H3JK9WQE",
            expiresAt: Date().addingTimeInterval(TimeInterval(duration.rawValue) * 3600), maxUses: maxUses)
    }

    func invites(planId: String) async throws(APIError) -> [InviteSummary] {
        PlanFixtures.invites
    }

    func revokeInvite(planId: String, inviteId: String) async throws(APIError) {}

    func preview(_ reference: InviteReference) async throws(APIError) -> InvitePreview {
        PlanFixtures.invitePreview
    }

    func accept(_ reference: InviteReference) async throws(APIError) -> PlanDetail {
        PlanFixtures.lisbonDetail
    }
}
