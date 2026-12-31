import PhotosUI
import SwiftUI

/// Adding or editing an expense: what, how much (in any currency, with the rate), who paid, who shares it and
/// how, which event it belongs to, and a receipt.
struct ExpenseFormSheet: View {
    @State private var viewModel: ExpenseFormViewModel
    @State private var isConfirmingDiscard = false
    @State private var isPickingReceipt = false
    @State private var pickedReceipt: PhotosPickerItem?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    init(viewModel: ExpenseFormViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let notice = viewModel.conflictNotice {
                    Section {
                        Label(notice, systemImage: "arrow.triangle.2.circlepath")
                            .foregroundStyle(.orange)
                    }
                }
                Group {
                    whatSection
                    amountSection
                    if viewModel.needsRate {
                        rateSection
                    }
                    if viewModel.isSolo {
                        soloSection
                    } else {
                        paidBySection
                        splitSection
                    }
                    eventSection
                    receiptSection
                }
                .disabled(viewModel.isSaving)
                if let problem = viewModel.saveProblem {
                    Section {
                        Text(problem).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(viewModel.isEditing ? "Edit expense" : "New expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if viewModel.hasChanges { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .disabled(viewModel.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.isSaving {
                        ProgressView()
                    } else {
                        Button(viewModel.isEditing ? "Save" : "Add") { Task { await viewModel.save() } }
                            .disabled(viewModel.isUploadingReceipt || (viewModel.isEditing && !viewModel.hasChanges))
                    }
                }
            }
            .interactiveDismissDisabled(viewModel.isSaving || viewModel.hasChanges)
            .confirmationDialog("Discard this expense?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
            } message: {
                Text("What you entered is not saved.")
            }
            .photosPicker(isPresented: $isPickingReceipt, selection: $pickedReceipt, matching: .images)
            .onChange(of: pickedReceipt) { _, item in
                guard let item else { return }
                pickedReceipt = nil
                Task {
                    if let picked = try? await item.loadTransferable(type: PickedImageFile.self) {
                        await viewModel.attachReceipt(file: picked.url)
                    } else {
                        viewModel.receiptUnreadable()
                    }
                }
            }
            .task { await viewModel.start() }
        }
    }

    // MARK: Sections

    private var whatSection: some View {
        Section {
            TextField("What for, e.g. Dinner at Ramiro", text: $viewModel.draft.title)
            problemText(.title)
        }
    }

    private var amountSection: some View {
        Section {
            HStack {
                TextField("Amount", text: $viewModel.draft.amountText)
                    .keyboardType(.decimalPad)
                    .font(.title3.monospacedDigit())
                Picker("Currency", selection: currencyBinding) {
                    ForEach(CurrencyMinorUnits.supportedCodes, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            problemText(.amount)
            problemText(.currency)
        } header: {
            Text("Amount paid")
        } footer: {
            if viewModel.isMoneyLocked {
                Text("Someone in this expense has left the plan: the amount, payer and split can't change.")
            } else if viewModel.needsRate {
                Text("Paid in another currency: it's converted to \(viewModel.planCurrency) once, at the rate below.")
            }
        }
        .disabled(viewModel.isMoneyLocked)
    }

    private var rateSection: some View {
        Section {
            HStack {
                Text("1 \(viewModel.draft.currency) =")
                    .foregroundStyle(.secondary)
                TextField("Rate", text: $viewModel.draft.rateText)
                    .keyboardType(.decimalPad)
                    .monospacedDigit()
                Text(viewModel.planCurrency)
                    .foregroundStyle(.secondary)
                if viewModel.isFetchingRate {
                    ProgressView()
                }
            }
            suggestionRow
            if let total = viewModel.convertedTotal {
                LabeledContent("In \(viewModel.planCurrency)") {
                    MoneyText(total).bold()
                }
            }
            problemText(.rate)
        } header: {
            Text("Exchange rate")
        } footer: {
            Text("Use the rate you actually paid at, if you know it. The amount is converted once and never changes later.")
        }
        .disabled(viewModel.isMoneyLocked)
    }

    @ViewBuilder
    private var suggestionRow: some View {
        if let suggestion = viewModel.suggestion {
            let day = suggestion.asOf.formatted(date: .abbreviated, time: .omitted)
            if viewModel.draft.rate == suggestion.rate {
                Label("Reference rate (\(suggestion.source), \(day)). You can change it.", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Button("Use the reference rate \(suggestion.rate.string) (\(suggestion.source), \(day))") {
                    viewModel.useSuggestion(suggestion)
                }
                .font(.footnote)
            }
        } else if viewModel.noSuggestion {
            HStack {
                Text("No reference rate for \(viewModel.draft.currency): enter the rate you paid at.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Try again") { Task { await viewModel.fetchSuggestion() } }
                    .font(.footnote)
                    .buttonStyle(.borderless)
            }
        }
    }

    @ViewBuilder
    private var paidBySection: some View {
        Section {
            switch viewModel.members {
            case .idle, .loading:
                ProgressView().frame(maxWidth: .infinity)
            case .failed(let problem):
                retryRow(problem.message)
            case .loaded(let members):
                Picker("Paid by", selection: $viewModel.draft.paidBy) {
                    Text("Choose").tag(String?.none)
                    ForEach(members.filter { viewModel.isActive($0.id) || $0.id == viewModel.draft.paidBy }) { member in
                        Text(name(member)).tag(Optional(member.id))
                    }
                }
            }
            problemText(.paidBy)
        }
        .disabled(viewModel.isMoneyLocked)
    }

    /// Only me in the plan: no payer or split to pick. The server's problems with them still show here.
    private var soloSection: some View {
        Section {
            Label("Paid by you, all yours", systemImage: "person")
                .accessibilityIdentifier("expense-solo")
            problemText(.paidBy)
            problemText(.participants)
            problemText(.split)
        } footer: {
            Text("You're the only one in this plan. Add people to split costs with them.")
        }
    }

    private var splitSection: some View {
        Section {
            Picker("Split", selection: splitTypeBinding) {
                ForEach(SplitType.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if let members = viewModel.members.value {
                let preview = viewModel.preview
                ForEach(members) { member in
                    ParticipantSplitRow(
                        user: member, isMe: member.id == viewModel.myId,
                        isPicked: viewModel.draft.participants.contains(member.id),
                        isPickable: viewModel.isActive(member.id),
                        splitType: viewModel.draft.splitType,
                        share: preview?[member.id].map { Money(amountMinor: $0, currency: viewModel.planCurrency) },
                        planCurrency: viewModel.planCurrency,
                        exactText: Binding(
                            get: { viewModel.draft.exactTexts[member.id] ?? "" },
                            set: { viewModel.setExactText($0, for: member.id) }),
                        shares: Binding(
                            get: { viewModel.draft.shareWeight(of: member.id) },
                            set: { viewModel.setShares($0, for: member.id) }),
                        onToggle: { viewModel.toggleParticipant(member.id) })
                }
            }
            problemText(.participants)
            problemText(.split)
        } header: {
            Text("Shared by")
        } footer: {
            splitFooter
        }
        .disabled(viewModel.isMoneyLocked)
    }

    @ViewBuilder
    private var splitFooter: some View {
        if viewModel.draft.splitType == .exact, let total = viewModel.convertedTotal {
            let entered = Money(amountMinor: viewModel.exactSum ?? 0, currency: viewModel.planCurrency)
            let formatter = MoneyFormatter(locale: locale)
            Text("Entered \(formatter.string(from: entered)) of \(formatter.string(from: total)). Only the people ticked share this cost.")
        } else {
            Text("Only the people ticked share this cost; the others owe nothing for it. Any leftover cent goes to the first people in the list.")
        }
    }

    private var eventSection: some View {
        Section {
            Picker("Event", selection: $viewModel.draft.eventId) {
                Text("None (whole plan)").tag(String?.none)
                ForEach(viewModel.events) { event in
                    Text(event.title).tag(Optional(event.id))
                }
                if let eventId = viewModel.draft.eventId, !viewModel.events.contains(where: { $0.id == eventId }) {
                    Text(viewModel.expense?.summary.eventTitle ?? String(localized: "Current event")).tag(Optional(eventId))
                }
            }
            problemText(.event)
        }
    }

    private var receiptSection: some View {
        Section {
            if viewModel.isUploadingReceipt {
                HStack {
                    ProgressView()
                    Text("Uploading the receipt…").foregroundStyle(.secondary)
                }
            } else if viewModel.draft.receiptMediaId != nil {
                HStack {
                    Label(viewModel.showsSavedReceipt ? "Receipt attached" : "New receipt attached",
                          systemImage: "doc.text.image")
                    Spacer()
                    Button("Remove", role: .destructive) { viewModel.removeReceipt() }
                        .buttonStyle(.borderless)
                }
            } else {
                Button {
                    isPickingReceipt = true
                } label: {
                    Label("Add a receipt photo", systemImage: "doc.text.viewfinder")
                }
            }
            if let problem = viewModel.receiptProblem {
                Text(problem).font(.footnote).foregroundStyle(.red)
            }
            problemText(.receipt)
        } footer: {
            if viewModel.isEditing && viewModel.draft.receiptMediaId == nil && viewModel.expense?.receiptMediaId != nil {
                Text("The saved receipt is deleted when you save.")
            }
        }
    }

    // MARK: Helpers

    private var currencyBinding: Binding<String> {
        Binding(get: { viewModel.draft.currency }, set: { code in Task { await viewModel.setCurrency(code) } })
    }

    private var splitTypeBinding: Binding<SplitType> {
        Binding(get: { viewModel.draft.splitType }, set: { viewModel.setSplitType($0) })
    }

    private func name(_ user: UserSummary) -> String {
        user.id == viewModel.myId ? String(localized: "You") : user.name
    }

    private func retryRow(_ message: String) -> some View {
        HStack {
            Text(message).foregroundStyle(.secondary)
            Spacer()
            Button("Try again") { Task { await viewModel.loadMembers() } }
                .buttonStyle(.borderless)
        }
    }

    @ViewBuilder
    private func problemText(_ field: ExpenseField) -> some View {
        if let problem = viewModel.problem(for: field) {
            Text(problem)
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }
}

#Preview("New") {
    ExpenseFormSheet(viewModel: ExpenseFormViewModel(
        mode: .create(eventId: nil), context: ExpenseFixtures.context, services: .preview, onSaved: { _ in }))
}

#Preview("Edit, in yen") {
    ExpenseFormSheet(viewModel: ExpenseFormViewModel(
        mode: .edit(ExpenseFixtures.ramenDetail), context: ExpenseFixtures.context, services: .preview,
        onSaved: { _ in }))
}

#Preview("Alone in the plan") {
    ExpenseFormSheet(viewModel: ExpenseFormViewModel(
        mode: .create(eventId: nil), context: ExpenseFixtures.soloContext, services: .preview, onSaved: { _ in }))
}
