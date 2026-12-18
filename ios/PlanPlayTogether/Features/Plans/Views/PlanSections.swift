import SwiftUI

/// The plan's sections that other features provide (itinerary, later chat and expenses). The app's composition
/// root fills them in, so this feature never depends on theirs; a missing one shows as "Soon".
struct PlanSections {
    var itinerary: (@MainActor (PlanContext) -> AnyView)?
    var chat: (@MainActor (PlanContext) -> AnyView)?
    var expenses: (@MainActor (PlanContext) -> AnyView)?

    static let none = PlanSections()
}
