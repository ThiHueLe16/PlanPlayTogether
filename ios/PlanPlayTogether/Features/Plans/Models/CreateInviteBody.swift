/// Body of `POST /plans/{planId}/invites`.
struct CreateInviteBody: Encodable, Hashable, Sendable {
    let expiresInHours: Int
    let maxUses: Int?
}
