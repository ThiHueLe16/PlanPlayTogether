import SwiftUI

/// One participant's part of an expense.
struct ExpenseSplitRow: View {
    let split: ExpenseSplit
    let isMe: Bool
    let isPayer: Bool

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(user: split.user, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(isMe ? String(localized: "You") : split.user.name)
                if isPayer {
                    Text("Paid").font(.caption).foregroundStyle(.secondary)
                } else if split.user.isFormerMember {
                    Text("Left the plan").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let weight = split.sharesWeight {
                Text("^[\(weight) share](inflect: true)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            MoneyText(split.share)
        }
    }
}

#Preview {
    List {
        ExpenseSplitRow(split: ExpenseFixtures.dinnerDetail.splits[0], isMe: true, isPayer: true)
        ExpenseSplitRow(split: ExpenseSplit(user: ExpenseFixtures.ben, share: ExpenseFixtures.eur(1_200), sharesWeight: 2),
                        isMe: false, isPayer: false)
    }
}
