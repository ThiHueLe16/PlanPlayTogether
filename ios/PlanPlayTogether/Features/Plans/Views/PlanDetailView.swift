import SwiftUI

/// One plan: what, where and when, where I stand, and who's in. Itinerary, chat and expenses open from here.
struct PlanDetailView: View {
    @State private var viewModel: PlanDetailViewModel
    @State private var showsInvites = false
    @Environment(\.locale) private var locale

    private let invitesRepository: any InvitesRepository

    init(viewModel: PlanDetailViewModel, invitesRepository: any InvitesRepository) {
        _viewModel = State(initialValue: viewModel)
        self.invitesRepository = invitesRepository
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
            }
        }
        .sheet(isPresented: $showsInvites) {
            if let plan = viewModel.detail.value {
                InvitesSheet(viewModel: InvitesViewModel(
                    planId: plan.id, planTitle: plan.title, repository: invitesRepository))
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
                comingSoon("Itinerary", systemImage: "calendar",
                           detail: AttributedString(localized: "^[\(plan.days.count) day](inflect: true)"))
                comingSoon("Chat", systemImage: "bubble.left.and.bubble.right",
                           badge: plan.unreadCount)
                comingSoon("Expenses", systemImage: "banknote", detail: AttributedString(plan.currency))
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
            invitesRepository: PreviewInvitesRepository())
    }
}
