import SwiftUI

/// Deleting a plan: what goes with it, then typing its title to confirm.
struct DeletePlanView: View {
    @State private var viewModel: DeletePlanViewModel
    @FocusState private var isTitleFocused: Bool

    init(viewModel: DeletePlanViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        AsyncStateView(viewModel.preview, retry: { await viewModel.loadPreview() }) { preview in
            content(preview)
        }
        .navigationTitle("Delete plan")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(viewModel.isDeleting)
        .task { await viewModel.loadPreview() }
    }

    private func content(_ preview: DeletionPreview) -> some View {
        Form {
            Section {
                Text("\u{201C}\(viewModel.plan.title)\u{201D} disappears for everyone in it, with:")
                count(preview.eventCount, Text("^[\(preview.eventCount) event](inflect: true)"), systemImage: "calendar")
                count(preview.photoCount, Text("^[\(preview.photoCount) photo](inflect: true)"), systemImage: "photo")
                count(preview.expenseCount, Text("^[\(preview.expenseCount) expense](inflect: true)"),
                      systemImage: "banknote")
                count(preview.messageCount, Text("^[\(preview.messageCount) chat message](inflect: true)"),
                      systemImage: "bubble.left.and.bubble.right")
            } footer: {
                Text("You can restore it from Recently deleted for 30 days. After that it's gone for good.")
            }

            if !preview.openBalances.isEmpty {
                Section {
                    ForEach(preview.openBalances) { balance in
                        LabeledContent {
                            MoneyText(balance.amount).bold()
                        } label: {
                            Text("\(balance.from.name) owes \(balance.to.name)")
                        }
                    }
                } header: {
                    Text("Open balances")
                } footer: {
                    Text("These aren't settled yet. Deleting the plan doesn't settle them.")
                }
            }

            Section {
                TextField(viewModel.plan.title, text: $viewModel.confirmText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($isTitleFocused)
                    .submitLabel(.done)
                    .disabled(viewModel.isDeleting)
            } header: {
                Text("Type the plan's title to confirm")
            } footer: {
                if let problem = viewModel.deleteProblem {
                    Text(problem).foregroundStyle(.red)
                }
            }

            Section {
                Button(role: .destructive) {
                    isTitleFocused = false
                    Task { await viewModel.delete() }
                } label: {
                    HStack {
                        Text("Delete plan")
                        if viewModel.isDeleting {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(!viewModel.canDelete)
            }
        }
    }

    private func count(_ value: Int, _ text: Text, systemImage: String) -> some View {
        Label {
            text
        } icon: {
            Image(systemName: systemImage)
        }
        .foregroundStyle(value == 0 ? .secondary : .primary)
    }
}

#Preview {
    NavigationStack {
        DeletePlanView(viewModel: DeletePlanViewModel(
            plan: PlanFixtures.lisbonDetail, settings: PreviewPlanSettingsRepository(), onDeleted: { _ in }))
    }
}
