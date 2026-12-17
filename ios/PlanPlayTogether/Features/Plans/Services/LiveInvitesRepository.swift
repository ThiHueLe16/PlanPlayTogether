struct LiveInvitesRepository: InvitesRepository {
    let api: APIClient

    func createInvite(planId: String, duration: InviteDuration, maxUses: Int?) async throws(APIError) -> CreatedInvite {
        try await api.send(InviteEndpoints.create(
            planId: planId, CreateInviteBody(expiresInHours: duration.rawValue, maxUses: maxUses)))
    }

    func invites(planId: String) async throws(APIError) -> [InviteSummary] {
        try await api.send(InviteEndpoints.list(planId: planId))
    }

    func revokeInvite(planId: String, inviteId: String) async throws(APIError) {
        _ = try await api.send(InviteEndpoints.revoke(planId: planId, inviteId: inviteId))
    }

    func preview(_ reference: InviteReference) async throws(APIError) -> InvitePreview {
        try await api.send(InviteEndpoints.preview(reference))
    }

    func accept(_ reference: InviteReference) async throws(APIError) -> PlanDetail {
        try await api.send(InviteEndpoints.accept(reference))
    }
}
