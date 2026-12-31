import SwiftUI

/// A plan's expenses, newest first, with where I stand on top (balances open from there). New expenses are added
/// from the toolbar. With an event, only that event's expenses (and new ones belong to it).
struct ExpensesView: View {
    @State private var viewModel: ExpensesViewModel
    @State private var isAdding = false

    private let services: ExpenseServices
    private let eventTitle: String?

    /// - Parameter eventTitle: the title when the list is one event's.
    init(viewModel: ExpensesViewModel, services: ExpenseServices, eventTitle: String? = nil) {
        _viewModel = State(initialValue: viewModel)
        self.services = services
        self.eventTitle = eventTitle
    }

    var body: some View {
        AsyncStateView(viewModel.expenses, retry: { await viewModel.load() }) { expenses in
            list(expenses)
        }
        .navigationTitle(eventTitle ?? String(localized: "Expenses"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.expenses.value != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add expense", systemImage: "plus") { isAdding = true }
                }
            }
        }
        .navigationDestination(for: ExpenseRoute.self) { route in
            switch route {
            case .expense(let id):
                ExpenseDetailView(
                    viewModel: ExpenseDetailViewModel(
                        expenseId: id, context: viewModel.context, repository: services.repository,
                        currentUser: services.currentUser, realtime: services.realtime,
                        onChanged: { Task { await viewModel.load() } }),
                    services: services,
                    onDeleted: { title in Task { await viewModel.expenseDeleted(id: id, title: title) } },
                    onGone: { title in Task { await viewModel.expenseGone(title: title) } })
            case .balances:
                BalancesView(viewModel: BalancesViewModel(
                    context: viewModel.context, repository: services.repository,
                    currentUser: services.currentUser, realtime: services.realtime))
            case .spending:
                PlanSpendingView(viewModel: PlanSpendingViewModel(
                    context: viewModel.context, repository: services.repository,
                    currentUser: services.currentUser, realtime: services.realtime))
            }
        }
        .sheet(isPresented: $isAdding) {
            ExpenseFormSheet(viewModel: ExpenseFormViewModel(
                mode: .create(eventId: viewModel.eventId), context: viewModel.context, services: services,
                onSaved: { _ in
                    isAdding = false
                    await viewModel.load()
                }))
        }
        .alert(
            "Expenses updated",
            isPresented: Binding(get: { viewModel.notice != nil }, set: { if !$0 { viewModel.notice = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.notice ?? "")
        }
        .task {
            if case .idle = viewModel.expenses { await viewModel.load() }
        }
        .task { await viewModel.followActivity() }
    }

    private func list(_ expenses: [ExpenseSummary]) -> some View {
        List {
            if let problem = viewModel.refreshProblem {
                Section {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                }
            }
            if viewModel.eventId == nil {
                Section {
                    spendingRow
                    if viewModel.isSolo {
                        soloRow
                    } else {
                        balancesRow
                    }
                }
            }
            Section {
                if expenses.isEmpty {
                    ContentUnavailableView {
                        Label("No expenses yet", systemImage: "banknote")
                    } description: {
                        Text(emptyText)
                    } actions: {
                        Button("Add expense") { isAdding = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
                ForEach(expenses) { expense in
                    NavigationLink(value: ExpenseRoute.expense(id: expense.id)) {
                        ExpenseRowView(expense: expense)
                    }
                }
                if viewModel.hasMore {
                    moreRow
                }
            } header: {
                if !expenses.isEmpty { Text("Newest first") }
            }
        }
        .refreshable { await viewModel.load() }
    }

    private var emptyText: String {
        if viewModel.eventId != nil {
            return String(localized: "Add what someone paid at this event, and pick who shares it.")
        }
        return viewModel.isSolo
            ? String(localized: "Add what you spent to keep track of it. Once others join, you can split costs with them.")
            : String(localized: "Add what someone paid, and pick who shares it. Balances update by themselves.")
    }

    /// Alone in the plan: nobody to owe or be owed, so no balances, just a hint.
    private var soloRow: some View {
        Label("Just you so far. Add people to the plan to split costs.", systemImage: "person")
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("expenses-solo")
    }

    @ViewBuilder
    private var balancesRow: some View {
        switch viewModel.balances {
        case .idle, .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .failed(let problem):
            HStack {
                Text(problem.message).foregroundStyle(.secondary)
                Spacer()
                if problem.canRetry {
                    Button("Try again") { Task { await viewModel.load() } }.buttonStyle(.borderless)
                }
            }
        case .loaded(let balances):
            NavigationLink(value: ExpenseRoute.balances) {
                BalanceSummaryRow(me: balances.me)
            }
            .accessibilityIdentifier("open-balances")
        }
    }

    @ViewBuilder
    private var spendingRow: some View {
        switch viewModel.spending {
        case .idle, .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .failed(let problem):
            HStack {
                Text(problem.message).foregroundStyle(.secondary)
                Spacer()
                if problem.canRetry {
                    Button("Try again") { Task { await viewModel.load() } }.buttonStyle(.borderless)
                }
            }
        case .loaded(let spending):
            NavigationLink(value: ExpenseRoute.spending) {
                SpendingTotalRow(spending: spending)
            }
            .accessibilityIdentifier("open-spending")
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
                    Button("Load more") { Task { await viewModel.loadMore() } }
                }
            }
            Spacer()
        }
        .onAppear {
            if viewModel.moreProblem == nil { Task { await viewModel.loadMore() } }
        }
    }
}

#Preview("Expenses") {
    NavigationStack {
        ExpensesView(
            viewModel: ExpensesViewModel(context: ExpenseFixtures.context, repository: PreviewExpensesRepository()),
            services: .preview)
    }
}

#Preview("One event's") {
    NavigationStack {
        ExpensesView(
            viewModel: ExpensesViewModel(
                context: ExpenseFixtures.context, eventId: "ev-dinner", repository: PreviewExpensesRepository()),
            services: .preview, eventTitle: "Dinner at Ramiro")
    }
}

#Preview("None yet") {
    NavigationStack {
        ExpensesView(
            viewModel: ExpensesViewModel(
                context: ExpenseFixtures.context,
                repository: PreviewExpensesRepository(page: CursorPage(items: [], nextCursor: nil))),
            services: .preview)
    }
}

#Preview("Alone in the plan") {
    NavigationStack {
        ExpensesView(
            viewModel: ExpensesViewModel(context: ExpenseFixtures.soloContext, repository: PreviewExpensesRepository()),
            services: .preview)
    }
}
