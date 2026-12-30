import SwiftUI

/// Join a plan: type the code (or paste the link), see which plan it is, then join.
struct JoinPlanSheet: View {
    @State private var viewModel: JoinPlanViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    init(viewModel: JoinPlanViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            Form {
                switch viewModel.phase {
                case .entering:
                    entry
                case .lookingUp:
                    ProgressView().frame(maxWidth: .infinity)
                case .found(let preview), .joining(let preview):
                    found(preview)
                }
            }
            .navigationTitle("Join a plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isJoining)
                }
            }
            .interactiveDismissDisabled(isJoining)
        }
        .task {
            if viewModel.startsWithLink { await viewModel.lookUp() }
        }
    }

    private var isJoining: Bool {
        if case .joining = viewModel.phase { return true }
        return false
    }

    private var entry: some View {
        Section {
            TextField("Code or invite link", text: $viewModel.input)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .submitLabel(.go)
                .onSubmit { Task { await viewModel.lookUp() } }
            Button("Find plan") { Task { await viewModel.lookUp() } }
                .disabled(!viewModel.canLookUp)
        } footer: {
            if let problem = viewModel.problem {
                Text(problem).foregroundStyle(.red)
            } else {
                Text("The code has 8 characters, e.g. K7Q2M9XD.")
            }
        }
    }

    @ViewBuilder
    private func found(_ preview: InvitePreview) -> some View {
        Section {
            PlanCoverView(url: preview.coverUrl, cornerRadius: 12)
                .frame(height: 120)
                .listRowInsets(EdgeInsets())
            VStack(alignment: .leading, spacing: 6) {
                Text(preview.planTitle).font(.title3.bold())
                Text(CalendarDateFormatter(locale: locale).string(from: preview.startDate, to: preview.endDate))
                    .foregroundStyle(.secondary)
                if let destination = preview.destination {
                    Text(destination).foregroundStyle(.secondary)
                }
            }
            HStack {
                if let inviter = preview.inviter {
                    AvatarView(user: inviter, size: 28)
                }
                Text(inviteLine(preview))
                    .font(.subheadline)
            }
        }

        Section {
            Button {
                Task { await viewModel.join() }
            } label: {
                HStack {
                    Spacer()
                    if case .joining = viewModel.phase {
                        ProgressView()
                    } else {
                        Text(preview.alreadyMember ? "Open plan" : "Join plan").bold()
                    }
                    Spacer()
                }
            }
            .disabled(viewModel.phase == .joining(preview))
            if !preview.alreadyMember {
                Button("Use another code") { viewModel.startOver() }
                    .disabled(viewModel.phase == .joining(preview))
            }
        } footer: {
            if let problem = viewModel.problem {
                Text(problem).foregroundStyle(.red)
            } else if preview.alreadyMember {
                Text("You're already in this plan.")
            }
        }
    }
}

extension JoinPlanSheet {
    private func inviteLine(_ preview: InvitePreview) -> AttributedString {
        let members = AttributedString(localized: "^[\(preview.memberCount) member](inflect: true)")
        guard let inviter = preview.inviter else { return members }
        return AttributedString(localized: "\(inviter.name) invited you") + " · " + members
    }
}

#Preview("Enter a code") {
    JoinPlanSheet(viewModel: JoinPlanViewModel(repository: PreviewInvitesRepository(), onJoined: { _ in }))
}

#Preview("Opened from a link") {
    JoinPlanSheet(viewModel: JoinPlanViewModel(
        repository: PreviewInvitesRepository(), reference: InviteReference(text: "K7Q2M9XD"), onJoined: { _ in }))
}
