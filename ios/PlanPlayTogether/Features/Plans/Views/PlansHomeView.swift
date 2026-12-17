import SwiftUI

/// The signed-in home: my plans, creating one, joining one with a code or link.
struct PlansHomeView: View {
    private enum Sheet: Identifiable {
        case create
        case join(InviteReference?)

        var id: String {
            switch self {
            case .create: "create"
            case .join(let reference): "join-\(reference?.value ?? "")"
            }
        }
    }

    @State private var list: PlanListViewModel
    @State private var path: [PlanRoute] = []
    @State private var sheet: Sheet?
    @State private var isConfirmingSignOut = false
    @State private var isShowingAlreadyCreated = false
    /// An invite link the app was opened with; taken as soon as it is shown.
    @Binding var pendingInvite: InviteReference?

    private let plansRepository: any PlansRepository
    private let invitesRepository: any InvitesRepository
    private let uploader: any MediaUploader
    private let onSignOut: @MainActor () async -> Void

    init(
        plansRepository: any PlansRepository,
        invitesRepository: any InvitesRepository,
        uploader: any MediaUploader,
        pendingInvite: Binding<InviteReference?>,
        onSignOut: @escaping @MainActor () async -> Void
    ) {
        self.plansRepository = plansRepository
        self.invitesRepository = invitesRepository
        self.uploader = uploader
        self.onSignOut = onSignOut
        _pendingInvite = pendingInvite
        _list = State(initialValue: PlanListViewModel(repository: plansRepository))
    }

    var body: some View {
        NavigationStack(path: $path) {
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
                            planId: id, preloaded: preloaded, repository: plansRepository,
                            onUnavailable: { list.remove(planId: $0) },
                            onLoaded: { list.update($0) }),
                        invitesRepository: invitesRepository)
                }
            }
        }
        .task {
            if case .idle = list.state { await list.load() }
        }
        .sheet(item: $sheet, onDismiss: showPendingInvite) { sheet in
            switch sheet {
            case .create:
                CreatePlanSheet(viewModel: CreatePlanViewModel(
                    repository: plansRepository, uploader: uploader, onCreated: { await open($0) },
                    onAlreadyCreated: {
                        self.sheet = nil
                        isShowingAlreadyCreated = true
                        await list.load()
                    }))
            case .join(let reference):
                JoinPlanSheet(viewModel: JoinPlanViewModel(
                    repository: invitesRepository, reference: reference, onJoined: { await open($0) }))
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

    /// A plan just created or joined: into the list and onto the screen.
    private func open(_ plan: PlanDetail) async {
        sheet = nil
        path = [.plan(id: plan.id, preloaded: plan)]
        await list.show(plan)
    }
}

#Preview("Plans") {
    PlansHomeView(
        plansRepository: PreviewPlansRepository(), invitesRepository: PreviewInvitesRepository(),
        uploader: PreviewMediaUploader(), pendingInvite: .constant(nil), onSignOut: {})
}

#Preview("No plans") {
    PlansHomeView(
        plansRepository: PreviewPlansRepository(plans: []), invitesRepository: PreviewInvitesRepository(),
        uploader: PreviewMediaUploader(), pendingInvite: .constant(nil), onSignOut: {})
}
