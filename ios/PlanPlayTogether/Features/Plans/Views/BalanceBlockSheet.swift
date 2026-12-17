import SwiftUI

/// Why leaving or removing was refused: the balances that are still open.
struct BalanceBlockSheet: View {
    let notice: BalanceBlockNotice
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(notice.blocks) { BalanceBlockRowView(block: $0, isAboutMe: notice.isAboutMe) }
                } header: {
                    Text(notice.message)
                        .textCase(nil)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .padding(.bottom, 8)
                } footer: {
                    Text("Settle up in Expenses. A payment counts once the other person confirms it.")
                }
            }
            .navigationTitle(notice.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    BalanceBlockSheet(notice: BalanceBlockNotice(
        title: "Settle up before leaving",
        message: "Everything you owe or are owed in this plan must be settled, and no payment may still wait for confirmation.",
        blocks: PlanFixtures.balanceBlocks, isAboutMe: true))
}
