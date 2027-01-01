import SwiftUI

/// The signed-in home: my plans, creating one, joining one with a code or link.
struct PlansHomeView: View {
    private enum Sheet: Identifiable {
        case create
        case join(InviteReference?)
        case recentlyDeleted
        case notificationPrePrompt
        case notificationSettings

        var id: String {
            switch self {
            case .create: "create"
            case .join(let reference): "join-\(reference?.value ?? "")"
            case .recentlyDeleted: "recently-deleted"
            case .notificationPrePrompt: "notification-pre-prompt"
            case .notificationSettings: "notification-settings"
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
    /// What a tapped notification opens inside its plan, once the plan has loaded (its screens need it).
    @State private var notificationFollowUp: NotificationTarget?
    /// A plan was just created or joined: once its sheet is closed, explain notifications (only the first time).
    @State private var offersNotifications = false
    /// An invite link the app was opened with; taken as soon as it is shown.
    @Binding var pendingInvite: InviteReference?
    @Environment(NotificationRouter.self) private var router: NotificationRouter?
    @Environment(PushRegistrar.self) private var registrar: PushRegistrar?
    @Environment(ChatOnScreen.self) private var chatOnScreen: ChatOnScreen?
    /// A tapped notification closed the sheet: nothing else opens on the way out (a waiting invite stays waiting).
    @State private var skipsAfterSheet = false
    @Environment(\.notificationScreens) private var notificationScreens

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
                // A filter that keeps nothing still shows its controls (and says so in the list).
                isEmpty: { [status = list.status] plans in plans.isEmpty && status == .all },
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
                            settings: repositories.settings, realtime: repositories.realtime,
                            onUnavailable: { planId in
                                list.remove(planId: planId)
                                if notificationFollowUp?.planId == planId { notificationFollowUp = nil }
                            },
                            onLoaded: { plan in
                                list.update(plan)
                                openNotificationFollowUp(in: plan)
                            }),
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
        .sheet(item: $sheet, onDismiss: afterSheet) { sheet in
            switch sheet {
            case .create:
                CreatePlanSheet(viewModel: CreatePlanViewModel(
                    repository: repositories.plans, uploader: repositories.uploader,
                    onCreated: { await open($0, offeringNotifications: true) },
                    onAlreadyCreated: {
                        self.sheet = nil
                        isShowingAlreadyCreated = true
                        await list.load()
                    }))
            case .join(let reference):
                JoinPlanSheet(viewModel: JoinPlanViewModel(
                    repository: repositories.invites, reference: reference,
                    onJoined: { await open($0, offeringNotifications: true) }))
            case .recentlyDeleted:
                DeletedPlansSheet(viewModel: DeletedPlansViewModel(
                    settings: repositories.settings, onRestored: { await open($0) }))
            case .notificationPrePrompt:
                notificationScreens.prePrompt? { self.sheet = nil }
            case .notificationSettings:
                notificationScreens.settings?()
            }
        }
        .onChange(of: router?.pending, initial: true) {
            openTappedNotification()
        }
        .onChange(of: navigation.path.isEmpty) { _, isEmpty in
            guard isEmpty else { return }
            // Back on the list before the plan loaded: the tap's screen is no longer wanted.
            notificationFollowUp = nil
            // An invite that waited for a tapped notification.
            if sheet == nil { showPendingInvite() }
        }
        .onChange(of: unreadTotal) { _, total in
            guard let total, let registrar else { return }
            Task { await registrar.showUnreadTotal(total) }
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
            Section {
                PlanListControls(
                    sort: list.sort, status: list.status, isUpdating: list.isReordering,
                    onSort: { sort in Task { await list.choose(sort: sort) } },
                    onStatus: { status in Task { await list.choose(status: status) } })
            }
            if plans.isEmpty {
                ContentUnavailableView(list.status.emptyMessage, systemImage: "calendar")
                    .accessibilityIdentifier("plans-filter-empty")
            }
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
                if notificationScreens.settings != nil {
                    Button("Notifications", systemImage: "bell") { sheet = .notificationSettings }
                }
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

    /// The plans' unread items, for the app icon (the loaded pages). Only from the unfiltered list: a status filter
    /// leaves the badge as it was.
    private var unreadTotal: Int? {
        guard list.status == .all, !list.isReordering else { return nil }
        return list.state.value?.reduce(0) { $0 + $1.unread.total }
    }

    private func afterSheet() {
        if skipsAfterSheet {
            skipsAfterSheet = false
            return
        }
        if offersNotifications {
            offersNotifications = false
            if let registrar, registrar.shouldOfferPrompt, notificationScreens.prePrompt != nil {
                registrar.markPrePromptShown()
                sheet = .notificationPrePrompt
                return
            }
        }
        showPendingInvite()
    }

    /// A tapped notification: its plan, and in it what it is about. Whatever was open is closed first.
    private func openTappedNotification() {
        guard let target = router?.take() else { return }
        // Already on screen: leave it be (and keep what is being written there).
        if chatOnScreen?.covers(target) == true { return }
        if sheet != nil {
            skipsAfterSheet = true
            sheet = nil
        }
        offersNotifications = false
        navigation.popToRoot()
        navigation.push(PlanRoute.plan(id: target.planId, preloaded: nil))
        notificationFollowUp = target.kind == .plan ? nil : target
    }

    /// Once: a later load of the plan (coming back to it) opens nothing, nor does one after the user moved on.
    private func openNotificationFollowUp(in plan: PlanDetail) {
        guard let target = notificationFollowUp, target.planId == plan.id else { return }
        notificationFollowUp = nil
        guard navigation.path.count == 1 else { return }
        switch target.kind {
        case .chat: navigation.push(PlanSectionRoute.chat)
        case .event: if let id = target.id { navigation.open(.event(id: id)) }
        case .expense: if let id = target.id { navigation.open(.expense(id: id)) }
        case .settlement: navigation.open(.payments)
        case .plan: break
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
    private func open(_ plan: PlanDetail, offeringNotifications: Bool = false) async {
        offersNotifications = offeringNotifications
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
