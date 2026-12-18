import SwiftUI

/// Where I stand with one person: the balance, the payment between us that waits for confirmation, "Settle up" when
/// I owe them, every expense and confirmed payment behind the number, and payments that were rejected or cancelled.
/// An expense line opens the expense; a payment opens its detail (proof, note, status).
struct PairwiseBalanceView: View {
    @State private var viewModel: PairwiseBalanceViewModel
    /// Set by "Settle up" with the debt of that moment: a refetch meanwhile must not empty the open sheet (the server
    /// still checks the amount against the debt when it is sent).
    @State private var settleUp: SettleUpRequest?
    @State private var openSettlement: Settlement?
    @Environment(\.planLinks) private var links

    private let services: SettlementServices

    init(viewModel: PairwiseBalanceViewModel, services: SettlementServices) {
        _viewModel = State(initialValue: viewModel)
        self.services = services
    }

    var body: some View {
        AsyncStateView(viewModel.state, retry: { await viewModel.load() }) { pair in
            List {
                if let problem = viewModel.refreshProblem {
                    Section {
                        Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                    }
                }
                Section {
                    header(pair)
                    if viewModel.canSettleUp {
                        Button {
                            if let owed = viewModel.owed { settleUp = SettleUpRequest(owed: owed) }
                        } label: {
                            Label("Settle up", systemImage: "arrow.left.arrow.right")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .listRowSeparator(.hidden)
                        .accessibilityIdentifier("settle-up")
                    } else if let blocker = viewModel.settleUpBlocker {
                        Text(blocker).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let pending = viewModel.pending {
                    Section {
                        Button {
                            openSettlement = pending
                        } label: {
                            SettlementRow(settlement: pending, myId: viewModel.myId, opens: true)
                        }
                        .tint(.primary)
                        .accessibilityIdentifier("pending-settlement")
                    } header: {
                        Text("Waiting for confirmation")
                    } footer: {
                        Text(pending.isTo(viewModel.myId)
                            ? "Confirm it once the money arrived; until then your balance doesn't change."
                            : "Your balance changes once \(pending.to.name) confirms it.")
                    }
                }
                Section {
                    if pair.items.isEmpty {
                        Text("Nothing between you yet.").foregroundStyle(.secondary)
                    }
                    ForEach(pair.items) { item in
                        itemRow(item)
                    }
                } header: {
                    Text("What makes up this balance")
                } footer: {
                    Text("Expenses one of you paid and the other shares, and confirmed payments between you. Newest first.")
                }
                if !viewModel.unsettledPayments.isEmpty {
                    Section {
                        ForEach(viewModel.unsettledPayments) { payment in
                            Button {
                                openSettlement = payment
                            } label: {
                                SettlementRow(settlement: payment, myId: viewModel.myId, opens: true)
                            }
                            .tint(.primary)
                            .accessibilityIdentifier("pair-payment-\(payment.id)")
                        }
                    } header: {
                        Text("Rejected or cancelled")
                    } footer: {
                        Text("These payments didn't change your balance.")
                    }
                }
            }
            .refreshable { await viewModel.load() }
        }
        .navigationTitle(viewModel.person.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $settleUp) { request in
            SettleUpSheet(viewModel: SettleUpViewModel(
                context: viewModel.context, creditor: viewModel.person, owed: request.owed, services: services,
                onDone: { notice in
                    settleUp = nil
                    await viewModel.settleUpFinished(notice: notice)
                }))
        }
        .sheet(item: $openSettlement) { settlement in
            SettlementDetailSheet(viewModel: SettlementDetailViewModel(
                settlement: settlement, context: viewModel.context, services: services,
                onChanged: { _ in await viewModel.settlementChanged() }))
        }
        .alert(
            "Payments",
            isPresented: Binding(get: { viewModel.notice != nil }, set: { if !$0 { viewModel.notice = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.notice ?? "")
        }
        .task { await viewModel.load() }
        .task { await viewModel.followActivity() }
    }

    private func header(_ pair: PairwiseBalance) -> some View {
        HStack(spacing: 12) {
            AvatarView(user: pair.with, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(caption(pair))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if !pair.net.isZero {
                    MoneyText(pair.net, style: .balance)
                        .font(.title2.weight(.semibold))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func caption(_ pair: PairwiseBalance) -> String {
        switch BalanceTone(pair.net) {
        case .owedToMe: String(localized: "\(pair.with.name) owes you")
        case .iOwe: String(localized: "You owe \(pair.with.name)")
        case .settled: String(localized: "You and \(pair.with.name) are settled up")
        }
    }

    @ViewBuilder
    private func itemRow(_ item: PairwiseItem) -> some View {
        let link = PlanLink.expense(id: item.itemId)
        let person = viewModel.person
        if let payment = viewModel.payment(for: item) {
            Button {
                openSettlement = payment
            } label: {
                PairwiseItemRow(item: item, person: person, opens: true)
            }
            .tint(.primary)
            .accessibilityIdentifier("pair-payment-\(payment.id)")
        } else if item.type == .expense, links.offers(link) {
            NavigationLink(value: link) { PairwiseItemRow(item: item, person: person) }
        } else {
            PairwiseItemRow(item: item, person: person)
        }
    }
}

#Preview("I owe") {
    NavigationStack {
        PairwiseBalanceView(
            viewModel: PairwiseBalanceViewModel(
                context: SettlementFixtures.context, counterparty: SettlementFixtures.maya, services: .preview),
            services: .preview)
    }
}

#Preview("Owed to me, pending") {
    NavigationStack {
        PairwiseBalanceView(
            viewModel: PairwiseBalanceViewModel(
                context: SettlementFixtures.context, counterparty: SettlementFixtures.ben, services: .preview),
            services: .preview)
    }
}
