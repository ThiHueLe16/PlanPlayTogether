import SwiftUI

/// One open debt between any two members: "Maya → Ben €9.30".
struct GroupPairRow: View {
    let pair: GroupPair
    let myId: String?

    var body: some View {
        HStack(spacing: 8) {
            AvatarView(user: pair.from, size: 24)
            Text(name(pair.from))
            Image(systemName: "arrow.right")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel("owes")
            AvatarView(user: pair.to, size: 24)
            Text(name(pair.to))
            Spacer()
            if let mine = myAmount {
                MoneyText(mine, style: .balance)
            } else {
                MoneyText(pair.amount)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    /// A pair I'm in, signed from my side: owed to me positive (green), owed by me negative (red).
    private var myAmount: Money? {
        guard let myId else { return nil }
        if pair.to.id == myId { return pair.amount }
        if pair.from.id == myId { return Money(amountMinor: -pair.amount.amountMinor, currency: pair.amount.currency) }
        return nil
    }

    private func name(_ user: UserSummary) -> String {
        user.id == myId ? String(localized: "You") : user.name
    }
}

#Preview {
    List {
        ForEach(ExpenseFixtures.balances.groupPairs) { GroupPairRow(pair: $0, myId: ExpenseFixtures.anna.id) }
    }
}
