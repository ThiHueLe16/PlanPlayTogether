import SwiftUI

/// The "Notifications" section of a plan's settings: muting this plan's pushes.
struct PlanNotificationsSection: View {
    @State private var viewModel: PlanNotificationsViewModel
    @Environment(PushRegistrar.self) private var registrar: PushRegistrar?

    init(viewModel: PlanNotificationsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        Section {
            switch viewModel.state {
            case .idle, .loading:
                ProgressView().frame(maxWidth: .infinity)
            case .failed(let error):
                VStack(alignment: .leading, spacing: 8) {
                    Text(error.message).foregroundStyle(.secondary)
                    if error.canRetry {
                        Button("Try again") { Task { await viewModel.load() } }
                    }
                }
            case .loaded(let muted):
                Toggle(isOn: Binding(get: { muted }, set: { value in Task { await viewModel.setMuted(value) } })) {
                    Label("Mute this plan", systemImage: "bell.slash")
                }
                .disabled(viewModel.isSaving)
                .accessibilityIdentifier("mute-plan")
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text(footer)
        }
        .task { await viewModel.load() }
        .alert(
            "Not saved",
            isPresented: Binding(get: { viewModel.problem != nil }, set: { if !$0 { viewModel.problem = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.problem ?? "")
        }
    }

    private var footer: LocalizedStringKey {
        if registrar?.permission == .denied {
            "Notifications are turned off for this app in iOS Settings."
        } else if viewModel.state.value == true {
            "No notifications from this plan. Its news still shows in the app."
        } else {
            "Get a notification when someone posts or changes something in this plan."
        }
    }
}

#Preview {
    List {
        PlanNotificationsSection(viewModel: PlanNotificationsViewModel(
            planId: PlanFixtures.lisbon.id, repository: PreviewNotificationsRepository()))
    }
}
