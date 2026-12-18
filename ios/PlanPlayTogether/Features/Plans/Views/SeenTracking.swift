import SwiftUI

/// Tells the plan screen when one of its sections is opened and closed, so that section's badge clears.
struct SeenTracking: ViewModifier {
    let route: PlanSectionRoute
    let viewModel: PlanDetailViewModel

    func body(content: Content) -> some View {
        content
            .onAppear { viewModel.viewed(route) }
            .onDisappear { viewModel.viewed(route, leaving: true) }
    }
}

#Preview {
    Text("Itinerary")
        .modifier(SeenTracking(
            route: .itinerary,
            viewModel: PlanDetailViewModel(
                planId: PlanFixtures.lisbon.id, preloaded: PlanFixtures.lisbonDetail,
                repository: PreviewPlansRepository())))
}
