import SwiftUI

/// Who paid what: everything the group spent, then each person (me first) with their part of the costs, what they
/// paid so far, and what they still have to pay or get back. Only confirmed payments count.
struct PlanSpendingView: View {
    @State private var viewModel: PlanSpendingViewModel

    init(viewModel: PlanSpendingViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        AsyncStateView(viewModel.state, retry: { await viewModel.load() }) { spending in
            List {
                if let problem = viewModel.refreshProblem {
                    Section {
                        Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                    }
                }
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Total spent").font(.headline)
                        MoneyText(spending.total)
                            .font(.largeTitle.bold())
                        Text("Everything the group paid for in this plan.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("spending-total")
                } footer: {
                    Text("Each part is someone's share of the expenses they took part in. Paid so far = what they paid for expenses, plus what they paid back to friends, minus what friends paid back to them. Part = paid so far + still to pay − gets back. Only confirmed payments count.")
                }
                if spending.members.allSatisfy({ $0.share.isZero && $0.isSettled }) {
                    Section {
                        ContentUnavailableView(
                            "Nothing spent yet", systemImage: "banknote",
                            description: Text("Add an expense, and everyone's part shows up here."))
                    }
                }
                ForEach(viewModel.people) { person in
                    PersonSpendingSection(person: person, isMe: viewModel.isMe(person))
                }
            }
            .refreshable { await viewModel.load() }
        }
        .navigationTitle("Who paid what")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
        .task { await viewModel.followActivity() }
    }
}

#Preview("Who paid what") {
    NavigationStack {
        PlanSpendingView(
            viewModel: PlanSpendingViewModel(
                context: ExpenseFixtures.context, repository: PreviewExpensesRepository(),
                currentUser: PreviewCurrentUserProvider(id: ExpenseFixtures.anna.id)))
    }
}
