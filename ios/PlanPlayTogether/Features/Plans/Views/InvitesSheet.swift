import SwiftUI

/// Invite people: make a link and code to share, see and withdraw the plan's open invites.
struct InvitesSheet: View {
    @State private var viewModel: InvitesViewModel
    @State private var confirmingRevoke: InviteSummary?
    @Environment(\.dismiss) private var dismiss

    init(viewModel: InvitesViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let created = viewModel.created {
                    shareSection(created)
                }
                newInviteSection
                openInvitesSection
            }
            .navigationTitle("Invite people")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog(
                "Withdraw this invite?", isPresented: isConfirmingRevoke, titleVisibility: .visible,
                presenting: confirmingRevoke
            ) { invite in
                Button("Withdraw", role: .destructive) { Task { await viewModel.revoke(invite) } }
            } message: { invite in
                Text("Code \(invite.joinCode) and its link stop working. People who already joined stay in the plan.")
            }
        }
        .task { await viewModel.load() }
    }

    private func shareSection(_ invite: CreatedInvite) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(invite.joinCode)
                    .font(.title.monospaced().bold())
                    .textSelection(.enabled)
                Text(invite.url.absoluteString)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            ShareLink(item: viewModel.shareMessage(for: invite)) {
                Label("Share invite", systemImage: "square.and.arrow.up")
            }
        } header: {
            Text("New invite")
        } footer: {
            Text("Share the link now — it's shown only once. The code stays visible below.")
        }
    }

    private var newInviteSection: some View {
        Section {
            Picker("Valid for", selection: $viewModel.duration) {
                ForEach(InviteDuration.allCases) { Text($0.label).tag($0) }
            }
            Toggle("Limit how many can join", isOn: $viewModel.limitsUses)
            if viewModel.limitsUses {
                Stepper("Up to \(viewModel.maxUses) people", value: $viewModel.maxUses,
                        in: InvitesViewModel.maxUsesRange)
            }
            Button {
                Task { await viewModel.createInvite() }
            } label: {
                if viewModel.isCreating {
                    ProgressView()
                } else {
                    Text(viewModel.created == nil ? "Create invite" : "Create another invite")
                }
            }
            .disabled(viewModel.isCreating)
        } footer: {
            if let problem = viewModel.problem {
                Text(problem).foregroundStyle(.red)
            }
        }
    }

    @ViewBuilder
    private var openInvitesSection: some View {
        Section("Open invites") {
            switch viewModel.invites {
            case .idle, .loading:
                ProgressView().frame(maxWidth: .infinity)
            case .failed(let error):
                Text(error.message).foregroundStyle(.secondary)
                if error.canRetry {
                    Button("Try again") { Task { await viewModel.load() } }
                }
            case .loaded(let invites) where invites.isEmpty:
                Text("No open invites.").foregroundStyle(.secondary)
            case .loaded(let invites):
                ForEach(invites) { invite in
                    InviteRowView(invite: invite, isRevoking: viewModel.revoking.contains(invite.inviteId))
                        .swipeActions {
                            Button("Withdraw", role: .destructive) { confirmingRevoke = invite }
                        }
                }
            }
        }
    }

    private var isConfirmingRevoke: Binding<Bool> {
        Binding(get: { confirmingRevoke != nil }, set: { if !$0 { confirmingRevoke = nil } })
    }
}

#Preview {
    InvitesSheet(viewModel: InvitesViewModel(
        planId: PlanFixtures.lisbon.id, planTitle: PlanFixtures.lisbon.title, repository: PreviewInvitesRepository()))
}
