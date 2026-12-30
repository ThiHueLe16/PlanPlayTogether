import SwiftUI

/// An expense in the list: what, who paid (and for which event), the amount in the plan currency, what it was
/// paid in when that differs, and my part.
struct ExpenseRowView: View {
    let expense: ExpenseSummary

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AvatarView(user: expense.paidBy, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.title)
                    .font(.body.weight(.medium))
                    .lineLimit(2)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                MoneyText(expense.amount)
                    .font(.body.weight(.semibold))
                if expense.isConverted {
                    MoneyText(expense.original)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let myShare = expense.myShare {
                    HStack(spacing: 2) {
                        Text("Your part")
                        MoneyText(myShare)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var subtitle: String {
        let paid = String(localized: "\(expense.paidBy.name) paid")
        guard let event = expense.eventTitle else { return paid }
        return "\(paid) · \(event)"
    }
}

#Preview {
    List {
        ExpenseRowView(expense: ExpenseFixtures.dinner)
        ExpenseRowView(expense: ExpenseFixtures.ramen)
    }
}
