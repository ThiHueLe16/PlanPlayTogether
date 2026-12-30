import SwiftUI

/// Who owes whom: me with each member (strict pairwise: debts are never passed on through someone else), and
/// every open pair in the group. Only confirmed payments reduce a balance. A member opens where I stand with them
/// (and settling up); the toolbar opens the plan's payments, when the app provides those screens.
struct BalancesView: View {
    @State private var viewModel: BalancesViewModel
    @Environment(\.planLinks) private var links
    @Environment(PlanNavigation.self) private var navigation: PlanNavigation?

    init(viewModel: BalancesViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        AsyncStateView(viewModel.state, retry: { await viewModel.load() }) { balances in
            List {
                if let problem = viewModel.refreshProblem {
                    Section {
                        Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                    }
                }
                Section {
                    BalanceSummaryRow(me: balances.me)
                }
                Section {
                    if balances.me.members.isEmpty {
                        Text("No one else is in the plan yet.").foregroundStyle(.secondary)
                    }
                    ForEach(viewModel.openMembers) { memberRow($0) }
                    ForEach(viewModel.settledMembers) { memberRow($0) }
                } header: {
                    Text("You and each member")
                } footer: {
                    Text("Each pair is counted on its own: what Ben owes you is never passed on to someone else. Only confirmed payments reduce a balance.")
                }
                Section("Everyone") {
                    if balances.groupPairs.isEmpty {
                        Label("Everyone is settled up.", systemImage: "checkmark.seal")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(balances.groupPairs) { GroupPairRow(pair: $0, myId: viewModel.myId) }
                }
            }
            .refreshable { await viewModel.load() }
        }
        .navigationTitle("Balances")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let navigation, links.offers(.payments) {
                ToolbarItem(placement: .primaryAction) {
                    // A button, not a link: toolbar placements may land in an overflow menu, where links don't push.
                    Button("Payments", systemImage: "arrow.left.arrow.right") { navigation.open(.payments) }
                }
            }
        }
        .task { await viewModel.load() }
        .task { await viewModel.followActivity() }
    }

    @ViewBuilder
    private func memberRow(_ balance: MemberBalance) -> some View {
        let link = PlanLink.balanceWith(user: balance.user)
        if links.offers(link) {
            NavigationLink(value: link) { MemberBalanceRow(balance: balance) }
                .accessibilityIdentifier("member-balance-\(balance.user.id)")
        } else {
            MemberBalanceRow(balance: balance)
        }
    }
}

#Preview {
    NavigationStack {
        BalancesView(
            viewModel: BalancesViewModel(
                context: ExpenseFixtures.context, repository: PreviewExpensesRepository(),
                currentUser: PreviewCurrentUserProvider()))
    }
}
