import SwiftUI

/// One plan: what, where and when, where I stand, and who's in. Itinerary, chat and expenses open from here.
struct PlanDetailView: View {
    @State private var viewModel: PlanDetailViewModel
    @State private var showsInvites = false
    @State private var isAddingGuest = false
    @Environment(\.locale) private var locale
    @Environment(\.planLinks) private var links
    @Environment(PlanNavigation.self) private var navigation: PlanNavigation?

    private let repositories: PlanScreenRepositories
    private let sections: PlanSections
    private let onExit: @MainActor (PlanExit) -> Void

    /// - Parameters:
    ///   - sections: the itinerary, chat and expenses screens, from other features.
    ///   - onExit: I left the plan or deleted it from its settings.
    init(
        viewModel: PlanDetailViewModel,
        repositories: PlanScreenRepositories,
        sections: PlanSections = .none,
        onExit: @escaping @MainActor (PlanExit) -> Void = { _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.repositories = repositories
        self.sections = sections
        self.onExit = onExit
    }

    var body: some View {
        AsyncStateView(viewModel.detail, retry: { await viewModel.load() }) { plan in
            content(plan)
        }
        .navigationTitle(viewModel.detail.value?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.detail.value != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Invite", systemImage: "person.badge.plus") { showsInvites = true }
                }
                ToolbarItem(placement: .secondaryAction) {
                    // A button, not a link: this placement may land in the overflow menu, where links don't push.
                    Button("Plan settings", systemImage: "gearshape") {
                        navigation?.push(PlanSectionRoute.settings)
                    }
                }
            }
        }
        .navigationDestination(for: PlanSectionRoute.self) { route in
            section(route)
        }
        .navigationDestination(for: PlanLink.self) { link in
            if let plan = viewModel.detail.value {
                links.view(for: link, in: plan.context)
            }
        }
        .sheet(isPresented: $showsInvites) {
            if let plan = viewModel.detail.value {
                InvitesSheet(viewModel: InvitesViewModel(
                    planId: plan.id, planTitle: plan.title, repository: repositories.invites))
            }
        }
        .sheet(isPresented: $isAddingGuest) {
            GuestNameSheet(guest: nil, onSave: { await viewModel.addGuest(named: $0) })
        }
        // Also runs on coming back from a pushed screen: chat (unread count), settings (members), expenses (balance).
        .task { await viewModel.load() }
        // Only while this screen is on top: a section pushed over it is seen anyway.
        .task { await viewModel.followActivity() }
    }

    private func content(_ plan: PlanDetail) -> some View {
        List {
            Section {
                header(plan)
            }

            Section {
                if plan.summary.showsBalance {
                    LabeledContent(BalanceTone(plan.myNetBalance).caption) {
                        if !plan.myNetBalance.isZero {
                            MoneyText(plan.myNetBalance, style: .balance).bold()
                        }
                    }
                }
                if sections.itinerary != nil {
                    NavigationLink(value: PlanSectionRoute.itinerary) {
                        HStack {
                            Label("Itinerary", systemImage: "calendar")
                            Spacer()
                            UnreadBadge(count: plan.unread.itinerary, kind: .updates)
                                .accessibilityIdentifier("unread-itinerary")
                            Text("^[\(plan.days.count) day](inflect: true)")
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    comingSoon("Itinerary", systemImage: "calendar",
                               detail: AttributedString(localized: "^[\(plan.days.count) day](inflect: true)"))
                }
                if sections.chat != nil {
                    NavigationLink(value: PlanSectionRoute.chat) {
                        HStack {
                            Label("Chat", systemImage: "bubble.left.and.bubble.right")
                            Spacer()
                            UnreadBadge(count: plan.unread.chat)
                                .accessibilityIdentifier("unread-chat")
                        }
                    }
                } else {
                    comingSoon("Chat", systemImage: "bubble.left.and.bubble.right", badge: plan.unread.chat)
                }
                if sections.expenses != nil {
                    NavigationLink(value: PlanSectionRoute.expenses) {
                        HStack {
                            Label("Expenses", systemImage: "banknote")
                            Spacer()
                            UnreadBadge(count: plan.unread.expenses, kind: .updates)
                                .accessibilityIdentifier("unread-expenses")
                            Text(plan.currency)
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    comingSoon("Expenses", systemImage: "banknote", detail: AttributedString(plan.currency))
                }
            }

            Section {
                members
                if viewModel.canAddGuests {
                    Button("Add guest", systemImage: "person.badge.plus") { isAddingGuest = true }
                        .accessibilityIdentifier("plan-add-guest")
                }
            } header: {
                Text("Members (\(plan.memberCount))")
            }
        }
        .refreshable { await viewModel.load() }
    }

    private func header(_ plan: PlanDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PlanCoverView(url: plan.coverUrl, cornerRadius: 12)
                .frame(height: 160)
            Text(plan.title)
                .font(.title2.bold())
            Label(CalendarDateFormatter(locale: locale).string(from: plan.startDate, to: plan.endDate),
                  systemImage: "calendar")
                .foregroundStyle(.secondary)
            if let destination = plan.destination {
                Label(destination, systemImage: "mappin.and.ellipse")
                    .foregroundStyle(.secondary)
            }
            if let description = plan.description {
                Text(description)
                    .padding(.top, 4)
            }
        }
        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
    }

    @ViewBuilder
    private var members: some View {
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
            ForEach(members) { MemberRowView(member: $0) }
        }
    }

    /// A screen pushed from here.
    @ViewBuilder
    private func section(_ route: PlanSectionRoute) -> some View {
        if let plan = viewModel.detail.value {
            switch route {
            case .itinerary: sections.itinerary?(plan.context).modifier(SeenTracking(route: route, viewModel: viewModel))
            case .chat: sections.chat?(plan.context).modifier(SeenTracking(route: route, viewModel: viewModel))
            case .expenses: sections.expenses?(plan.context).modifier(SeenTracking(route: route, viewModel: viewModel))
            case .settings:
                PlanSettingsView(
                    viewModel: PlanSettingsViewModel(
                        plan: plan, settings: repositories.settings, plans: repositories.plans,
                        currentUser: repositories.currentUser, onChanged: { viewModel.apply($0) }, onExit: onExit),
                    repositories: repositories)
            }
        }
    }

    /// The plan's sections that arrive with the next features.
    private func comingSoon(
        _ title: LocalizedStringKey, systemImage: String, detail: AttributedString? = nil, badge: Int = 0
    ) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            UnreadBadge(count: badge)
            if let detail {
                Text(detail).foregroundStyle(.secondary)
            }
            Text("Soon")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}

#Preview {
    NavigationStack {
        PlanDetailView(
            viewModel: PlanDetailViewModel(
                planId: PlanFixtures.lisbon.id, repository: PreviewPlansRepository(),
                settings: PreviewPlanSettingsRepository()),
            repositories: .preview)
    }
}
