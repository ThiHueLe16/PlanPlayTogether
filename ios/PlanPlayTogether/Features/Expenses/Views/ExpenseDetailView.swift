import SwiftUI

/// One expense: the amount (and what it was paid in, at which rate), who paid, who shares it and how, the
/// receipt; editing and deleting for its creator, its payer and the plan's owner.
struct ExpenseDetailView: View {
    @State private var viewModel: ExpenseDetailViewModel
    @State private var isEditing = false
    @State private var isConfirmingDelete = false
    @State private var showsReceipt = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    private let services: ExpenseServices
    private let onDeleted: @MainActor (String) -> Void
    private let onGone: @MainActor (String) -> Void

    /// - Parameters:
    ///   - onDeleted: I deleted it (its title).
    ///   - onGone: someone else deleted it meanwhile (its title).
    init(
        viewModel: ExpenseDetailViewModel,
        services: ExpenseServices,
        onDeleted: @escaping @MainActor (String) -> Void = { _ in },
        onGone: @escaping @MainActor (String) -> Void = { _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.services = services
        self.onDeleted = onDeleted
        self.onGone = onGone
    }

    var body: some View {
        AsyncStateView(viewModel.detail, retry: { await viewModel.load() }) { expense in
            content(expense)
        }
        .navigationTitle(viewModel.detail.value?.summary.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.canChange {
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit") { isEditing = true }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Delete expense", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
                        // The server refuses while someone in it has left the plan (the lock notice says why).
                        .disabled(viewModel.isDeleting || viewModel.detail.value?.involvesFormerMember == true)
                }
            }
        }
        .sheet(isPresented: $isEditing) {
            if let expense = viewModel.detail.value {
                ExpenseFormSheet(viewModel: ExpenseFormViewModel(
                    mode: .edit(expense), context: viewModel.context, services: services,
                    onSaved: { saved in
                        isEditing = false
                        viewModel.apply(saved)
                    }))
            }
        }
        .sheet(isPresented: $showsReceipt) {
            if let expense = viewModel.detail.value, let url = expense.receiptUrl {
                ReceiptSheet(url: url, title: expense.summary.title)
            }
        }
        .confirmationDialog(
            "Delete \u{201C}\(viewModel.detail.value?.summary.title ?? "")\u{201D}?",
            isPresented: $isConfirmingDelete, titleVisibility: .visible
        ) {
            Button("Delete expense", role: .destructive) {
                Task { await viewModel.delete() }
            }
        } message: {
            Text("It's removed for everyone in the plan, and the balances change accordingly.")
        }
        .alert(
            "Not possible right now",
            isPresented: Binding(get: { viewModel.problem != nil }, set: { if !$0 { viewModel.problem = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.problem ?? "")
        }
        .onChange(of: viewModel.isDeleted) { _, isDeleted in
            guard isDeleted else { return }
            let title = viewModel.detail.value?.summary.title ?? ""
            dismiss()
            onDeleted(title)
        }
        .onChange(of: viewModel.isGone) { _, isGone in
            guard isGone else { return }
            let title = viewModel.detail.value?.summary.title ?? ""
            dismiss()
            onGone(title)
        }
        .task { await viewModel.load() }
        .task { await viewModel.followActivity() }
    }

    private func content(_ expense: ExpenseDetail) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    MoneyText(expense.summary.amount)
                        .font(.largeTitle.bold())
                    if expense.summary.isConverted {
                        conversion(expense.summary)
                    }
                    if let myShare = viewModel.myShare {
                        HStack(spacing: 4) {
                            Text("Your part")
                            MoneyText(myShare)
                        }
                        .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
                LabeledContent("Paid by") {
                    HStack(spacing: 6) {
                        AvatarView(user: expense.summary.paidBy, size: 22)
                        Text(name(expense.summary.paidBy))
                    }
                }
                if let event = expense.summary.eventTitle {
                    LabeledContent("Event", value: event)
                }
                LabeledContent("Added") {
                    Text(String(localized: "\(name(expense.createdBy)), \(expense.summary.createdAt.formatted(date: .abbreviated, time: .shortened))"))
                }
            }

            Section {
                ForEach(expense.splits) { split in
                    ExpenseSplitRow(
                        split: split, isMe: split.user.id == viewModel.myId,
                        isPayer: split.user.id == expense.summary.paidBy.id)
                }
            } header: {
                Text("Split \(expense.splitType.title.lowercased()) among ^[\(expense.splits.count) person](inflect: true)")
            } footer: {
                Text("Only these people share this cost; other members owe nothing for it.")
            }

            if expense.receiptUrl != nil {
                Section {
                    Button {
                        showsReceipt = true
                    } label: {
                        Label("Show receipt", systemImage: "doc.text.image")
                    }
                }
            }

            if expense.involvesFormerMember {
                Section {
                    Label("Someone in this expense has left the plan, so its amount and split can't change any more.",
                          systemImage: "lock")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .refreshable { await viewModel.load() }
    }

    private func conversion(_ summary: ExpenseSummary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text("Paid")
                MoneyText(summary.original)
            }
            Text(rateLine(summary))
                .font(.caption)
        }
        .foregroundStyle(.secondary)
    }

    private func rateLine(_ summary: ExpenseSummary) -> String {
        let rate = "1 \(summary.original.currency) = \(summary.fx.rate.value.formatted(.number.precision(.fractionLength(0...8)).locale(locale))) \(summary.amount.currency)"
        switch summary.fx.source {
        case .suggested:
            let day = summary.fx.asOf.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? ""
            return String(localized: "\(rate) · suggested rate of \(day)")
        case .manual:
            return String(localized: "\(rate) · entered rate")
        case .none:
            return rate
        }
    }

    private func name(_ user: UserSummary) -> String {
        user.id == viewModel.myId ? String(localized: "You") : user.name
    }
}

#Preview {
    NavigationStack {
        ExpenseDetailView(
            viewModel: ExpenseDetailViewModel(
                expenseId: ExpenseFixtures.ramen.id, context: ExpenseFixtures.context,
                repository: PreviewExpensesRepository(), currentUser: PreviewCurrentUserProvider()),
            services: .preview)
    }
}
