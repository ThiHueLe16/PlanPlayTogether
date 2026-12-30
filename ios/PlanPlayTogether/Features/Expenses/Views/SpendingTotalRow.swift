import SwiftUI

/// The plan's total spending on the expenses list, leading to who paid what.
struct SpendingTotalRow: View {
    let spending: PlanSpending

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Total spent")
                    .font(.headline)
                Spacer()
                MoneyText(spending.total)
                    .font(.title3.bold())
            }
            Text("See each person's part, what they paid and what's left")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    List {
        SpendingTotalRow(spending: ExpenseFixtures.spending)
        SpendingTotalRow(spending: PlanSpending(currency: "EUR", total: ExpenseFixtures.eur(0), members: []))
    }
}
