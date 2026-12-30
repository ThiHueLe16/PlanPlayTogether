/// A screen pushed from the plan screen. A value on the navigation path (see `PlanNavigation`), so screens pushed
/// further from these keep their place.
enum PlanSectionRoute: Hashable, Sendable {
    case itinerary
    case chat
    case expenses
    case settings
}
