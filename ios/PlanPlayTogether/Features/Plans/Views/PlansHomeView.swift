import SwiftUI

/// The signed-in home: my plans, creating one, joining one with a code or link.
struct PlansHomeView: View {
    private enum Sheet: Identifiable {
        case create
        case join(InviteReference?)
        case recentlyDeleted

        var id: String {
            switch self {
            case .create: "create"
            case .join(let reference): "join-\(reference?.value ?? "")"
            case .recentlyDeleted: "recently-deleted"
            }
        }
    }

    @State private var list: PlanListViewModel
    /// Every screen under the plans is a value on this path (see `PlanNavigation`).
    @State private var navigation = PlanNavigation()
    @State private var sheet: Sheet?
    @State private var isConfirmingSignOut = false
    @State private var isShowingAlreadyCreated = false
    /// Said after a plan was deleted (also by leaving it last): how to get it back.
    @State private var deletedNotice: String?
    /// An invite link the app was opened with; taken as soon as it is shown.
    @Binding var pendingInvite: InviteReference?

    private let repositories: PlanScreenRepositories
    private let sections: PlanSections
    private let onSignOut: @MainActor () async -> Void

    init(
        repositories: PlanScreenRepositories,
        sections: PlanSections = .none,
        pendingInvite: Binding<InviteReference?>,
        onSignOut: @escaping @MainActor () async -> Void
    ) {
        self.repositories = repositories
        self.sections = sections
        self.onSignOut = onSignOut
        _pendingInvite = pendingInvite
        _list = State(initialValue: PlanListViewModel(repository: repositories.plans))
    }

    var body: some View {
        NavigationStack(path: $navigation.path) {
            AsyncStateView(
                list.state,
                empty: EmptyStateContent(
                    "No plans yet", systemImage: "map",
                    message: String(localized: "Create a plan, or join one with an invite code.")),
                retry: { await list.load() }
            ) { plans in
                planList(plans)
            }
            .navigationTitle("Plans")
            .toolbar { toolbar }
            .navigationDestination(for: PlanRoute.self) { route in
                switch route {
                case .plan(let id, let preloaded):
                    PlanDetailView(
                        viewModel: PlanDetailViewModel(
                            planId: id, preloaded: preloaded, repository: repositories.plans,
                            onUnavailable: { list.remove(planId: $0) },
                            onLoaded: { list.update($0) }),
                        repositories: repositories,
                        sections: sections,
                        onExit: { exit(planId: id, $0) })
                }
            }
        }
        .environment(navigation)
        .task {
            if case .idle = list.state { await list.load() }
        }
        .sheet(item: $sheet, onDismiss: showPendingInvite) { sheet in
            switch sheet {
            case .create:
                CreatePlanSheet(viewModel: CreatePlanViewModel(
                    repository: repositories.plans, uploader: repositories.uploader, onCreated: { await open($0) },
                    onAlreadyCreated: {
                        self.sheet = nil
                        isShowingAlreadyCreated = true
                        await list.load()
                    }))
            case .join(let reference):
                JoinPlanSheet(viewModel: JoinPlanViewModel(
                    repository: repositories.invites, reference: reference, onJoined: { await open($0) }))
            case .recentlyDeleted:
                DeletedPlansSheet(viewModel: DeletedPlansViewModel(
                    settings: repositories.settings, onRestored: { await open($0) }))
            }
        }
        .onChange(of: pendingInvite, initial: true) {
            // While another sheet is up (a plan half-created), the invite waits until it is closed.
            if sheet == nil { showPendingInvite() }
        }
        .alert("Your plan was already created", isPresented: $isShowingAlreadyCreated) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("An earlier try went through before the connection dropped, so changes made after it weren't saved. You'll find the plan in your list.")
        }
        .alert(
            "Plan deleted",
            isPresented: Binding(get: { deletedNotice != nil }, set: { if !$0 { deletedNotice = nil } })
        ) {
            Button("OK", role: .cancel) {}
            Button("Recently deleted") { sheet = .recentlyDeleted }
        } message: {
            Text(deletedNotice ?? "")
        }
        .confirmationDialog("Sign out?", isPresented: $isConfirmingSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { Task { await onSignOut() } }
        } message: {
            Text("You'll need a new code to sign in again on this device.")
        }
    }

    private func planList(_ plans: [PlanSummary]) -> some View {
        List {
            ForEach(plans) { plan in
                NavigationLink(value: PlanRoute.plan(id: plan.id, preloaded: nil)) {
                    PlanRowView(plan: plan)
                }
                .onAppear {
                    if plan.id == plans.last?.id { Task { await list.loadMore() } }
                }
            }
            if list.isLoadingMore {
                ProgressView().frame(maxWidth: .infinity)
            }
            if let problem = list.listProblem {
                Section {
                    Text(problem).foregroundStyle(.secondary)
                    if list.hasMore {
                        Button("Try again") { Task { await list.loadMore() } }
                    }
                }
            }
        }
        .refreshable { await list.load() }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Button("Recently deleted", systemImage: "trash") { sheet = .recentlyDeleted }
                Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    isConfirmingSignOut = true
                }
            } label: {
                Label("Account", systemImage: "person.crop.circle")
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("New plan", systemImage: "plus") { sheet = .create }
                Button("Join with a code", systemImage: "ticket") { sheet = .join(nil) }
            } label: {
                Label("Add", systemImage: "plus")
            }
        }
    }

    private func showPendingInvite() {
        guard let reference = pendingInvite else { return }
        pendingInvite = nil
        sheet = .join(reference)
    }

    /// I left a plan or deleted it: back to the list, without it.
    private func exit(planId: String, _ exit: PlanExit) {
        navigation.popToRoot()
        list.remove(planId: planId)
        if case .deleted(let title, let purgeAfter) = exit {
            let until = purgeAfter.map { $0.formatted(date: .abbreviated, time: .omitted) }
            deletedNotice = until.map {
                String(localized: "\u{201C}\(title)\u{201D} can be restored from Recently deleted until \($0).")
            } ?? String(localized: "\u{201C}\(title)\u{201D} can be restored from Recently deleted for 30 days.")
        }
    }

    /// A plan just created, joined or restored: into the list and onto the screen.
    private func open(_ plan: PlanDetail) async {
        sheet = nil
        navigation.popToRoot()
        navigation.push(PlanRoute.plan(id: plan.id, preloaded: plan))
        await list.show(plan)
    }
}

#Preview("Plans") {
    PlansHomeView(repositories: .preview, pendingInvite: .constant(nil), onSignOut: {})
}

#Preview("No plans") {
    PlansHomeView(
        repositories: PlanScreenRepositories(
            plans: PreviewPlansRepository(plans: []), invites: PreviewInvitesRepository(),
            settings: PreviewPlanSettingsRepository(), uploader: PreviewMediaUploader()),
        pendingInvite: .constant(nil), onSignOut: {})
}
