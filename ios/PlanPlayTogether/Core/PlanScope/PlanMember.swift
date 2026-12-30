import Foundation

/// An entry of `GET /plans/{planId}/members`.
struct PlanMember: Decodable, Hashable, Sendable, Identifiable {
    let user: UserSummary
    let role: PlanRole
    let status: MemberStatus
    let joinedAt: Date
    let leftAt: Date?

    var id: String { user.id }
}
