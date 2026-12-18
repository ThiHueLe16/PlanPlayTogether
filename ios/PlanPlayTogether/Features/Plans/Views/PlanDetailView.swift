import SwiftUI

/// One plan: what, where and when, where I stand, and who's in. Itinerary, chat and expenses open from here.
struct PlanDetailView: View {
    @State private var viewModel: PlanDetailViewModel
    @State private var showsInvites = false
    @State private var showsSettings = false
    @State private var showsChat = false
    @Environment(\.locale) private var locale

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
                    Button("Plan settings", systemImage: "gearshape") { showsSettings = true }
                        .disabled(viewModel.detail.value == nil)
                }
            }
        }
        .navigationDestination(isPresented: $showsSettings) {
            if let plan = viewModel.detail.value {
                PlanSettingsView(
                    viewModel: PlanSettingsViewModel(
                        plan: plan, settings: repositories.settings, plans: repositories.plans,
                        onChanged: { viewModel.apply($0) }, onExit: onExit),
                    repositories: repositories)
            }
        }
        .navigationDestination(isPresented: $showsChat) {
            if let plan = viewModel.detail.value, let chat = sections.chat {
                chat(plan.context)
            }
        }
        .onChange(of: showsChat) { _, isShown in
            // The unread count went down while reading.
            if !isShown { Task { await viewModel.load() } }
        }
        .onChange(of: showsSettings) { _, isShown in
            // Members may have been removed or handed the plan meanwhile.
            if !isShown { Task { await viewModel.loadMembers() } }
        }
        .sheet(isPresented: $showsInvites) {
            if let plan = viewModel.detail.value {
                InvitesSheet(viewModel: InvitesViewModel(
                    planId: plan.id, planTitle: plan.title, repository: repositories.invites))
            }
        }
        .task { await viewModel.load() }
    }

    private func content(_ plan: PlanDetail) -> some View {
        List {
            Section {
                header(plan)
            }

            Section {
                LabeledContent(BalanceTone(plan.myNetBalance).caption) {
                    if !plan.myNetBalance.isZero {
                        MoneyText(plan.myNetBalance, style: .balance).bold()
                    }
                }
                if let itinerary = sections.itinerary {
                    NavigationLink {
                        itinerary(plan.context)
                    } label: {
                        LabeledContent {
                            Text("^[\(plan.days.count) day](inflect: true)")
                        } label: {
                            Label("Itinerary", systemImage: "calendar")
                        }
                    }
                } else {
                    comingSoon("Itinerary", systemImage: "calendar",
                               detail: AttributedString(localized: "^[\(plan.days.count) day](inflect: true)"))
                }
                if sections.chat != nil {
                    Button {
                        showsChat = true
                    } label: {
                        HStack {
                            Label("Chat", systemImage: "bubble.left.and.bubble.right")
                            Spacer()
                            UnreadBadge(count: plan.unreadCount)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .foregroundStyle(.primary)
                } else {
                    comingSoon("Chat", systemImage: "bubble.left.and.bubble.right", badge: plan.unreadCount)
                }
                if let expenses = sections.expenses {
                    NavigationLink {
                        expenses(plan.context)
                    } label: {
                        LabeledContent {
                            Text(plan.currency)
                        } label: {
                            Label("Expenses", systemImage: "banknote")
                        }
                    }
                } else {
                    comingSoon("Expenses", systemImage: "banknote", detail: AttributedString(plan.currency))
                }
            }

            Section {
                members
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
            viewModel: PlanDetailViewModel(planId: PlanFixtures.lisbon.id, repository: PreviewPlansRepository()),
            repositories: .preview)
    }
}
