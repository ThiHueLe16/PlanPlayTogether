import SwiftUI

/// A plan's settings: editing and deleting it (owner), its members, handing it over, leaving it.
struct PlanSettingsView: View {
    private enum Sheet: String, Identifiable {
        case edit
        case transfer

        var id: String { rawValue }
    }

    @State private var viewModel: PlanSettingsViewModel
    @State private var sheet: Sheet?
    @State private var memberToRemove: PlanMember?
    @State private var isConfirmingLeave = false
    @Environment(\.notificationScreens) private var notificationScreens

    private let repositories: PlanScreenRepositories

    init(viewModel: PlanSettingsViewModel, repositories: PlanScreenRepositories) {
        _viewModel = State(initialValue: viewModel)
        self.repositories = repositories
    }

    var body: some View {
        List {
            if viewModel.isOwner {
                ownerSection
            }
            membersSection
            notificationScreens.planMute?(viewModel.plan.id)
            leaveSection
        }
        .navigationTitle("Plan settings")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(viewModel.isBusy)
        .navigationDestination(for: PlanSettingsRoute.self) { route in
            switch route {
            case .deletePlan:
                DeletePlanView(viewModel: DeletePlanViewModel(
                    plan: viewModel.plan, settings: repositories.settings,
                    onDeleted: { viewModel.didDelete(purgeAfter: $0) }))
            }
        }
        .refreshable { await viewModel.load() }
        .task { await viewModel.load() }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .edit:
                EditPlanSheet(viewModel: EditPlanViewModel(
                    plan: viewModel.plan, settings: repositories.settings, plans: repositories.plans,
                    uploader: repositories.uploader,
                    onSaved: { updated in
                        viewModel.apply(updated)
                        self.sheet = nil
                    },
                    onRebased: { viewModel.apply($0) }))
            case .transfer:
                TransferOwnershipSheet(
                    planTitle: viewModel.plan.title, members: viewModel.otherMembers,
                    onConfirm: { member in Task { await viewModel.transferOwnership(to: member) } })
            }
        }
        .sheet(isPresented: Binding(
            get: { viewModel.balanceBlock != nil }, set: { if !$0 { viewModel.balanceBlock = nil } }
        )) {
            if let notice = viewModel.balanceBlock {
                BalanceBlockSheet(notice: notice)
            }
        }
        .alert(
            "Not possible right now",
            isPresented: Binding(get: { viewModel.problem != nil }, set: { if !$0 { viewModel.problem = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.problem ?? "")
        }
        .confirmationDialog(
            memberToRemove.map { "Remove \($0.user.name)?" } ?? "",
            isPresented: Binding(get: { memberToRemove != nil }, set: { if !$0 { memberToRemove = nil } }),
            titleVisibility: .visible, presenting: memberToRemove
        ) { member in
            Button("Remove \(member.user.name)", role: .destructive) {
                Task { await viewModel.remove(member) }
            }
        } message: { member in
            Text("\(member.user.name) loses access to \u{201C}\(viewModel.plan.title)\u{201D}: its itinerary, chat and expenses. Only an invite made after this brings them back.")
        }
        .confirmationDialog(
            "Leave \u{201C}\(viewModel.plan.title)\u{201D}?", isPresented: $isConfirmingLeave, titleVisibility: .visible
        ) {
            Button(viewModel.isLastMember ? "Leave and delete" : "Leave plan", role: .destructive) {
                Task { await viewModel.leave() }
            }
        } message: {
            Text(viewModel.leaveImpact)
        }
    }

    private var ownerSection: some View {
        Section {
            Button("Edit details", systemImage: "pencil") { sheet = .edit }
                .disabled(viewModel.isBusy)
            if !viewModel.otherMembers.isEmpty {
                Button("Transfer ownership", systemImage: "person.crop.circle.badge.checkmark") { sheet = .transfer }
                    .disabled(viewModel.isBusy)
            }
            NavigationLink(value: PlanSettingsRoute.deletePlan) {
                Label("Delete plan", systemImage: "trash")
                    .foregroundStyle(.red)
            }
            .disabled(viewModel.isBusy)
        } header: {
            Text("Plan")
        }
    }

    @ViewBuilder
    private var membersSection: some View {
        Section {
            switch viewModel.members {
            case .idle, .loading:
                ProgressView().frame(maxWidth: .infinity)
            case .failed(let error):
                VStack(alignment: .leading, spacing: 8) {
                    Text(error.message).foregroundStyle(.secondary)
                    if error.canRetry {
                        Button("Try again") { Task { await viewModel.loadMembers() } }
                    }
                }
            case .loaded(let members):
                ForEach(members) { member in
                    memberRow(member)
                }
            }
        } header: {
            Text("Members (\(viewModel.plan.memberCount))")
        } footer: {
            if viewModel.isOwner && !viewModel.otherMembers.isEmpty {
                Text("Swipe a member to remove them.")
            }
        }
    }

    private func memberRow(_ member: PlanMember) -> some View {
        HStack {
            MemberRowView(member: member)
            if isPending(for: member) {
                ProgressView()
            }
        }
        .swipeActions {
            if viewModel.isOwner && member.role != .owner {
                Button("Remove", role: .destructive) { memberToRemove = member }
                    .disabled(viewModel.isBusy)
            }
        }
    }

    private var leaveSection: some View {
        Section {
            Button(role: .destructive) {
                Task {
                    await viewModel.refreshPlan()
                    // Someone may have joined meanwhile: an owner then hands over first.
                    if !viewModel.mustTransferBeforeLeaving { isConfirmingLeave = true }
                }
            } label: {
                HStack {
                    Label("Leave plan", systemImage: "rectangle.portrait.and.arrow.right")
                    if viewModel.pending == .leave {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(viewModel.isBusy || viewModel.mustTransferBeforeLeaving)
        } footer: {
            if viewModel.mustTransferBeforeLeaving {
                Text("As the owner, make someone else the owner before you leave.")
            } else {
                Text("You can leave once all your balances in this plan are settled.")
            }
        }
    }

    private func isPending(for member: PlanMember) -> Bool {
        switch viewModel.pending {
        case .remove(let userId), .transfer(let userId): userId == member.id
        case .leave, nil: false
        }
    }
}

#Preview("Owner") {
    NavigationStack {
        PlanSettingsView(
            viewModel: PlanSettingsViewModel(
                plan: PlanFixtures.lisbonDetail, settings: PreviewPlanSettingsRepository(),
                plans: PreviewPlansRepository(), onChanged: { _ in }, onExit: { _ in }),
            repositories: .preview)
    }
}
