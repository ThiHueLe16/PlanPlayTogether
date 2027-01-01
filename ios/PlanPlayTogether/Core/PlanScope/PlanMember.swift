import Foundation

/// An entry of `GET /plans/{planId}/members`; `addedBy` (a user id) only for guests.
struct PlanMember: Decodable, Hashable, Sendable, Identifiable {
    let user: UserSummary
    let role: PlanRole
    let status: MemberStatus
    let joinedAt: Date
    let leftAt: Date?
    let addedBy: String?

    init(
        user: UserSummary, role: PlanRole, status: MemberStatus, joinedAt: Date, leftAt: Date?, addedBy: String? = nil
    ) {
        self.user = user
        self.role = role
        self.status = status
        self.joinedAt = joinedAt
        self.leftAt = leftAt
        self.addedBy = addedBy
    }

    var id: String { user.id }
}
