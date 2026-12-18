import SwiftUI

/// Who owes whom: me with each member (strict pairwise: debts are never passed on through someone else), and
/// every open pair in the group. Only confirmed payments reduce a balance.
struct BalancesView: View {
    @State private var viewModel: BalancesViewModel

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
                    ForEach(viewModel.openMembers) { MemberBalanceRow(balance: $0) }
                    ForEach(viewModel.settledMembers) { MemberBalanceRow(balance: $0) }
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
        .task { await viewModel.load() }
        .task { await viewModel.followActivity() }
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
