import SwiftUI

/// The plan's payments: those waiting for me to confirm, those waiting for someone else, and the history. A
/// payment opens its detail, where it is confirmed, rejected or cancelled.
struct SettlementsView: View {
    @State private var viewModel: SettlementsViewModel
    @State private var openSettlement: Settlement?

    private let services: SettlementServices

    init(viewModel: SettlementsViewModel, services: SettlementServices) {
        _viewModel = State(initialValue: viewModel)
        self.services = services
    }

    var body: some View {
        AsyncStateView(
            viewModel.state,
            empty: EmptyStateContent(
                "No payments yet", systemImage: "arrow.left.arrow.right",
                message: String(localized: "Open someone you owe in Balances and tap Settle up.")),
            retry: { await viewModel.load() }
        ) { _ in
            list
        }
        .navigationTitle("Payments")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $openSettlement) { settlement in
            SettlementDetailSheet(viewModel: SettlementDetailViewModel(
                settlement: settlement, context: viewModel.context, services: services,
                onChanged: { changed in await viewModel.apply(changed) }))
        }
        .task {
            if case .idle = viewModel.state { await viewModel.load() }
        }
        .task { await viewModel.followActivity() }
    }

    private var list: some View {
        List {
            if let problem = viewModel.refreshProblem {
                Section {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                }
            }
            section("Waiting for you", viewModel.waitingForMe,
                    footer: "Confirm a payment once the money arrived, or reject it.")
            section("Waiting for others", viewModel.waitingForOthers, footer: nil)
            section("History", viewModel.history, footer: nil)
            if viewModel.hasMore {
                moreRow
            }
        }
        .refreshable { await viewModel.load() }
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, _ settlements: [Settlement], footer: LocalizedStringKey?) -> some View {
        if !settlements.isEmpty {
            Section {
                ForEach(settlements) { settlement in
                    Button {
                        openSettlement = settlement
                    } label: {
                        SettlementRow(settlement: settlement, myId: viewModel.myId, opens: true)
                    }
                    .tint(.primary)
                    .accessibilityIdentifier("settlement-\(settlement.id)")
                }
            } header: {
                Text(title)
            } footer: {
                if let footer { Text(footer) }
            }
        }
    }

    private var moreRow: some View {
        HStack {
            Spacer()
            if viewModel.isLoadingMore {
                ProgressView()
            } else {
                VStack(spacing: 4) {
                    if let problem = viewModel.moreProblem {
                        Text(problem).font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Load older payments") { Task { await viewModel.loadMore() } }
                }
            }
            Spacer()
        }
        .task { await viewModel.loadMore() }
    }
}

#Preview {
    NavigationStack {
        SettlementsView(
            viewModel: SettlementsViewModel(context: SettlementFixtures.context, services: .preview),
            services: .preview)
    }
}

#Preview("Empty") {
    NavigationStack {
        SettlementsView(
            viewModel: SettlementsViewModel(
                context: SettlementFixtures.context,
                services: SettlementServices(
                    repository: PreviewSettlementsRepository(page: CursorPage(items: [], nextCursor: nil)),
                    realtime: OfflineRealtimeClient(), currentUser: PreviewCurrentUserProvider(),
                    uploader: PreviewMediaUploader())),
            services: .preview)
    }
}
