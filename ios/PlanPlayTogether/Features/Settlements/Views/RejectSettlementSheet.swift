import SwiftUI

/// Rejecting a payment to me: why the money didn't arrive, so the person who paid can check. Asks once more before
/// sending, saying what it changes.
struct RejectSettlementSheet: View {
    let viewModel: SettlementDetailViewModel

    @State private var reason = ""
    @State private var isConfirming = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. Nothing arrived on my account", text: $reason, axis: .vertical)
                        .lineLimit(2...6)
                        .accessibilityIdentifier("reject-reason")
                    if let problem = viewModel.rejectProblem {
                        Text(problem).font(.footnote).foregroundStyle(.red)
                    }
                } header: {
                    Text("Why are you rejecting it?")
                } footer: {
                    Text("\(viewModel.settlement.from.name) sees this reason.")
                }
                .disabled(viewModel.isWorking)
            }
            .navigationTitle("Reject payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(viewModel.isWorking)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.isWorking {
                        ProgressView()
                    } else {
                        Button("Reject") { isConfirming = true }
                            .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .interactiveDismissDisabled(viewModel.isWorking)
            .confirmationDialog(
                "Reject \(viewModel.settlement.from.name)'s payment?", isPresented: $isConfirming,
                titleVisibility: .visible
            ) {
                Button("Reject payment", role: .destructive) {
                    Task {
                        if await viewModel.reject(reason: reason) { dismiss() }
                    }
                }
            } message: {
                Text("Your balance with \(viewModel.settlement.from.name) stays as it is. They can send a new payment.")
            }
        }
    }
}

#Preview {
    RejectSettlementSheet(viewModel: SettlementDetailViewModel(
        settlement: SettlementFixtures.pendingFromBen, context: SettlementFixtures.context, services: .preview))
}
