import SwiftUI

/// One payment: who paid whom, how much, the proof and the note, and (while it waits) confirming or rejecting it
/// (the person paid) or cancelling it (the person who paid). Each asks first, saying what it changes.
struct SettlementDetailSheet: View {
    @State private var viewModel: SettlementDetailViewModel
    @State private var isConfirming = false
    @State private var isCancelling = false
    @State private var isRejecting = false
    @State private var showsProof = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    init(viewModel: SettlementDetailViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    private var settlement: Settlement { viewModel.settlement }
    private var amountText: String { MoneyFormatter(locale: locale).string(from: settlement.amount) }

    var body: some View {
        NavigationStack {
            List {
                summarySection
                proofSection
                if let note = settlement.note {
                    Section("Note") { Text(note) }
                }
                if let reason = settlement.rejectReason {
                    Section("Why it was rejected") { Text(reason) }
                }
                actionsSection
            }
            .navigationTitle("Payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .interactiveDismissDisabled(viewModel.isWorking)
            .confirmationDialog(
                "Confirm \(settlement.from.name)'s payment of \(amountText)?", isPresented: $isConfirming,
                titleVisibility: .visible
            ) {
                Button("Confirm payment") { Task { await viewModel.confirm() } }
            } message: {
                Text("\(settlement.from.name)'s balance with you goes down by \(amountText). Only confirm if the money arrived.")
            }
            .confirmationDialog(
                "Cancel your payment of \(amountText)?", isPresented: $isCancelling, titleVisibility: .visible
            ) {
                Button("Cancel payment", role: .destructive) { Task { await viewModel.cancel() } }
                Button("Keep it", role: .cancel) {}
            } message: {
                Text("\(settlement.to.name) won't be asked to confirm it, and your balance doesn't change. You can send a new one.")
            }
            .alert(
                "Payment not changed",
                isPresented: Binding(get: { viewModel.problem != nil }, set: { if !$0 { viewModel.problem = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.problem ?? "")
            }
            .sheet(isPresented: $isRejecting) {
                RejectSettlementSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $showsProof) {
                if let url = settlement.proofUrl { ProofSheet(url: url) }
            }
            .task { await viewModel.start() }
        }
    }

    private var summarySection: some View {
        Section {
            HStack(spacing: 12) {
                AvatarView(user: settlement.from, size: 40)
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                AvatarView(user: settlement.to, size: 40)
                Spacer()
                MoneyText(settlement.amount)
                    .font(.title2.weight(.semibold))
            }
            LabeledContent("From", value: name(settlement.from))
            LabeledContent("To", value: name(settlement.to))
            LabeledContent("Status", value: viewModel.statusLabel)
            LabeledContent("Sent", value: settlement.createdAt.formatted(.dateTime.day().month().year().hour().minute()))
            if let decidedAt = settlement.decidedAt {
                LabeledContent("Decided", value: decidedAt.formatted(.dateTime.day().month().year().hour().minute()))
            }
        }
    }

    @ViewBuilder
    private var proofSection: some View {
        if let url = settlement.proofUrl {
            Section("Proof") {
                Button {
                    showsProof = true
                } label: {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFit()
                        case .failure:
                            Label("Proof not available", systemImage: "photo").foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                        default:
                            ProgressView().frame(maxWidth: .infinity)
                        }
                    }
                    .frame(maxHeight: 220)
                }
                .accessibilityLabel("Proof of payment")
                .accessibilityHint("Opens it full size")
                // Its link is valid for a few minutes only: a payment left open needs a new one.
                if viewModel.isRefreshing {
                    ProgressView().frame(maxWidth: .infinity)
                } else if !viewModel.isGone {
                    Button("Reload proof", systemImage: "arrow.clockwise") { Task { await viewModel.refresh() } }
                        .font(.footnote)
                }
            }
        }
    }

    @ViewBuilder
    private var actionsSection: some View {
        if let startProblem = viewModel.startProblem, settlement.isPending {
            Section {
                Text(startProblem).foregroundStyle(.secondary)
                Button("Try again") { Task { await viewModel.start() } }
            } footer: {
                Text("The app needs to know who you are to offer confirming or cancelling.")
            }
        }
        if viewModel.canDecide {
            Section {
                Button("Confirm payment") { isConfirming = true }
                    .disabled(viewModel.isWorking)
                    .accessibilityIdentifier("settlement-confirm")
                Button("Reject…", role: .destructive) { isRejecting = true }
                    .disabled(viewModel.isWorking)
            } footer: {
                Text("Check that \(amountText) arrived before confirming.")
            }
        } else if viewModel.canCancel {
            Section {
                Button("Cancel payment", role: .destructive) { isCancelling = true }
                    .disabled(viewModel.isWorking)
            } footer: {
                Text("Waiting for \(settlement.to.name) to confirm.")
            }
        }
        if viewModel.isWorking {
            Section { ProgressView().frame(maxWidth: .infinity) }
        }
    }

    private func name(_ user: UserSummary) -> String {
        if settlement.isFrom(viewModel.myId) && user.id == settlement.from.id { return String(localized: "You") }
        if settlement.isTo(viewModel.myId) && user.id == settlement.to.id { return String(localized: "You") }
        return user.name
    }
}

#Preview("Waiting for me") {
    SettlementDetailSheet(viewModel: SettlementDetailViewModel(
        settlement: SettlementFixtures.pendingFromBen, context: SettlementFixtures.context, services: .preview))
}

#Preview("Rejected") {
    SettlementDetailSheet(viewModel: SettlementDetailViewModel(
        settlement: SettlementFixtures.rejectedFromBen, context: SettlementFixtures.context, services: .preview))
}
