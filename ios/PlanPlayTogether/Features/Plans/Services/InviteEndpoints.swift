/// The invite calls (contract §6). Tokens and codes are URL-safe, so they go into the path as they are.
enum InviteEndpoints {
    static func create(planId: String, _ body: CreateInviteBody) -> Endpoint<CreatedInvite> {
        Endpoint(.post, "/plans/\(planId)/invites", body: body)
    }

    static func list(planId: String) -> Endpoint<[InviteSummary]> {
        Endpoint(.get, "/plans/\(planId)/invites")
    }

    static func revoke(planId: String, inviteId: String) -> Endpoint<EmptyResponse> {
        Endpoint(.delete, "/plans/\(planId)/invites/\(inviteId)")
    }

    static func preview(_ reference: InviteReference) -> Endpoint<InvitePreview> {
        Endpoint(.get, "/invites/\(reference.value)")
    }

    static func accept(_ reference: InviteReference) -> Endpoint<PlanDetail> {
        Endpoint(.post, "/invites/\(reference.value)/accept")
    }
}
