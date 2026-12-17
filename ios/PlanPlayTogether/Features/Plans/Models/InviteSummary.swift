import Foundation

/// A usable invite of a plan (`GET /plans/{planId}/invites`): no token, only the join code.
struct InviteSummary: Decodable, Hashable, Sendable, Identifiable {
    let inviteId: String
    let joinCode: String
    let expiresAt: Date
    let useCount: Int
    let maxUses: Int?

    var id: String { inviteId }
}
