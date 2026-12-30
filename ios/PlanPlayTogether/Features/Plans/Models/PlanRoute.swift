/// Where the plans navigation stack can go.
enum PlanRoute: Hashable, Sendable {
    /// A plan by id; `preloaded` (just created or joined) is shown at once while it reloads.
    case plan(id: String, preloaded: PlanDetail?)
}
