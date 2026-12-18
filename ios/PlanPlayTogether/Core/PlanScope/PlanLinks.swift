import SwiftUI

/// The screens behind each `PlanLink`, from the features that own them. The app's composition root provides them
/// through the environment, so features never depend on each other; a link that isn't provided is not offered.
struct PlanLinks: Sendable {
    var expense: (@MainActor @Sendable (PlanContext, _ expenseId: String) -> AnyView)?
    var event: (@MainActor @Sendable (PlanContext, _ eventId: String) -> AnyView)?
    var eventExpenses: (@MainActor @Sendable (PlanContext, _ eventId: String, _ eventTitle: String) -> AnyView)?

    func offers(_ link: PlanLink) -> Bool {
        switch link {
        case .expense: expense != nil
        case .event: event != nil
        case .eventExpenses: eventExpenses != nil
        }
    }

    @MainActor
    @ViewBuilder
    func view(for link: PlanLink, in context: PlanContext) -> some View {
        switch link {
        case .expense(let id): expense?(context, id)
        case .event(let id): event?(context, id)
        case .eventExpenses(let id, let title): eventExpenses?(context, id, title)
        }
    }
}

extension EnvironmentValues {
    @Entry var planLinks = PlanLinks()
}
