import Foundation

/// What an invite leads to (`GET /invites/{tokenOrCode}`), shown before joining.
struct InvitePreview: Decodable, Hashable, Sendable {
    let planId: String
    let planTitle: String
    let destination: String?
    let startDate: CalendarDate
    let endDate: CalendarDate
    let coverUrl: URL?
    /// Omitted in the rare case the inviter's account no longer exists.
    let inviter: UserSummary?
    let memberCount: Int
    let alreadyMember: Bool
}
