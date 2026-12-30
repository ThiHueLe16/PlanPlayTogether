/// Inviting people to a plan, and joining one by invite.
protocol InvitesRepository: Sendable {
    func createInvite(planId: String, duration: InviteDuration, maxUses: Int?) async throws(APIError) -> CreatedInvite

    func invites(planId: String) async throws(APIError) -> [InviteSummary]

    func revokeInvite(planId: String, inviteId: String) async throws(APIError)

    func preview(_ reference: InviteReference) async throws(APIError) -> InvitePreview

    /// Idempotent: accepting a plan I'm already in answers the same plan.
    func accept(_ reference: InviteReference) async throws(APIError) -> PlanDetail
}
