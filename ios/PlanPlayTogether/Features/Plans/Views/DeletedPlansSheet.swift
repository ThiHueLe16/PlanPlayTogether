import SwiftUI

/// "Recently deleted": plans I deleted, with how long each can still be restored.
struct DeletedPlansSheet: View {
    @State private var viewModel: DeletedPlansViewModel
    @Environment(\.dismiss) private var dismiss

    init(viewModel: DeletedPlansViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            AsyncStateView(
                viewModel.state,
                empty: EmptyStateContent(
                    "Nothing deleted", systemImage: "trash",
                    message: String(localized: "Plans you delete stay here for 30 days.")),
                retry: { await viewModel.load() }
            ) { plans in
                List {
                    Section {
                        ForEach(plans) { row($0) }
                    } footer: {
                        Text("A restored plan comes back for everyone in it, and you become its owner.")
                    }
                }
                .refreshable { await viewModel.load() }
            }
            .navigationTitle("Recently deleted")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .disabled(viewModel.restoringId != nil)
                }
            }
            .alert(
                viewModel.problemTitle,
                isPresented: Binding(get: { viewModel.problem != nil }, set: { if !$0 { viewModel.problem = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.problem ?? "")
            }
        }
        .interactiveDismissDisabled(viewModel.restoringId != nil)
        .task { await viewModel.load() }
    }

    private func row(_ plan: DeletedPlan) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(plan.title)
                Text("Restorable until \(plan.purgeAfter.formatted(date: .abbreviated, time: .omitted))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if viewModel.restoringId == plan.id {
                ProgressView()
            } else {
                Button("Restore") { Task { await viewModel.restore(plan) } }
                    .buttonStyle(.bordered)
                    .disabled(viewModel.restoringId != nil)
            }
        }
    }
}

#Preview {
    DeletedPlansSheet(viewModel: DeletedPlansViewModel(settings: PreviewPlanSettingsRepository(), onRestored: { _ in }))
}

#Preview("Empty") {
    DeletedPlansSheet(viewModel: DeletedPlansViewModel(
        settings: PreviewPlanSettingsRepository(deleted: []), onRestored: { _ in }))
}
