/// A change on the plan settings screen that is on its way to the server.
enum PlanSettingsAction: Hashable, Sendable {
    case leave
    case remove(userId: String)
    case transfer(userId: String)
}
