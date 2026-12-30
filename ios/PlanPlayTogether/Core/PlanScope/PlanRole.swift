/// A member's role in a plan.
enum PlanRole: String, Decodable, Hashable, Sendable {
    case owner = "OWNER"
    case member = "MEMBER"
}
