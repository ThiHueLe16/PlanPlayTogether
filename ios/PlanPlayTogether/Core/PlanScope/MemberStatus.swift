/// Whether someone is still in a plan (`plan_members` rows are never deleted).
enum MemberStatus: String, Decodable, Hashable, Sendable {
    case active = "ACTIVE"
    case left = "LEFT"
    case removed = "REMOVED"
}
