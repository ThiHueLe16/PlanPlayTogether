import PhotosUI
import SwiftUI

/// "Settle up": the amount I paid (at most what I owe), a screenshot of the payment and an optional note. The
/// balance changes once the person paid confirms it.
struct SettleUpSheet: View {
    @State private var viewModel: SettleUpViewModel
    @State private var isConfirmingDiscard = false
    @State private var isPickingProof = false
    @State private var pickedProof: PhotosPickerItem?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    init(viewModel: SettleUpViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    amountSection
                    proofSection
                    noteSection
                }
                .disabled(viewModel.isSending)
                if let problem = viewModel.sendProblem {
                    Section {
                        Text(problem).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Pay \(viewModel.creditor.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if viewModel.hasChanges { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .disabled(viewModel.isSending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.isSending {
                        ProgressView()
                    } else {
                        Button("Send") { Task { await viewModel.send() } }
                            .disabled(viewModel.isUploadingProof)
                            .accessibilityIdentifier("settle-up-send")
                    }
                }
            }
            .interactiveDismissDisabled(viewModel.isSending || viewModel.hasChanges)
            .confirmationDialog("Discard this payment?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                Button("Discard", role: .destructive) { dismiss() }
            } message: {
                Text("Nothing is sent to \(viewModel.creditor.name).")
            }
            .photosPicker(isPresented: $isPickingProof, selection: $pickedProof, matching: .images)
            .onChange(of: pickedProof) { _, item in
                guard let item else { return }
                pickedProof = nil
                Task {
                    if let picked = try? await item.loadTransferable(type: PickedImageFile.self) {
                        await viewModel.attachProof(file: picked.url)
                    } else {
                        viewModel.proofUnreadable()
                    }
                }
            }
        }
    }

    private var amountSection: some View {
        Section {
            HStack {
                TextField("Amount", text: $viewModel.draft.amountText)
                    .keyboardType(.decimalPad)
                    .font(.title3.monospacedDigit())
                    .accessibilityIdentifier("settle-up-amount")
                Text(viewModel.owed.currency)
                    .foregroundStyle(.secondary)
            }
            problemText(.amount)
        } header: {
            Text("Amount you paid")
        } footer: {
            Text("You owe \(viewModel.creditor.name) \(MoneyFormatter(locale: locale).string(from: viewModel.owed)). You can pay part of it.")
        }
    }

    private var proofSection: some View {
        Section {
            if viewModel.isUploadingProof {
                HStack {
                    ProgressView()
                    Text("Uploading the screenshot…").foregroundStyle(.secondary)
                }
            } else if viewModel.draft.proofMediaId != nil {
                HStack {
                    Label("Screenshot attached", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Spacer()
                    Button("Remove", role: .destructive) { viewModel.removeProof() }
                        .buttonStyle(.borderless)
                }
            } else {
                Button {
                    isPickingProof = true
                } label: {
                    Label("Add a screenshot of the payment", systemImage: "photo.badge.checkmark")
                }
            }
            if let problem = viewModel.proofProblem {
                Text(problem).font(.footnote).foregroundStyle(.red)
            }
            problemText(.proof)
        } header: {
            Text("Proof")
        } footer: {
            Text("For example the bank transfer or the payment app's receipt. Only members of the plan can see it.")
        }
    }

    private var noteSection: some View {
        Section("Note (optional)") {
            TextField("e.g. Dinner and taxi", text: $viewModel.draft.note, axis: .vertical)
                .lineLimit(1...4)
            problemText(.note)
        }
    }

    @ViewBuilder
    private func problemText(_ field: SettlementField) -> some View {
        if let problem = viewModel.problem(for: field) {
            Text(problem)
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }
}

#Preview {
    SettleUpSheet(viewModel: SettleUpViewModel(
        context: SettlementFixtures.context, creditor: SettlementFixtures.maya, owed: SettlementFixtures.eur(1_450),
        services: .preview, onDone: { _ in }))
}
