import SwiftUI

/// Where I stand with one member: "Ben owes you €32.00" (green), "You owe Anna €14.50" (red), or settled (grey);
/// and a payment between us waiting for confirmation.
struct MemberBalanceRow: View {
    let balance: MemberBalance

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(user: balance.user, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(balance.user.name)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(BalanceTone(balance.net).color)
                if balance.pendingSettlementId != nil {
                    Label("Payment waiting for confirmation", systemImage: "hourglass")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            if !balance.net.isZero {
                MoneyText(balance.net, style: .balance)
                    .font(.body.weight(.semibold))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var caption: String {
        switch BalanceTone(balance.net) {
        case .owedToMe: String(localized: "owes you")
        case .iOwe: String(localized: "you owe")
        case .settled: String(localized: "settled up")
        }
    }
}

#Preview {
    List {
        MemberBalanceRow(balance: MemberBalance(user: ExpenseFixtures.ben, net: ExpenseFixtures.eur(3_200), pendingSettlementId: nil))
        MemberBalanceRow(balance: MemberBalance(user: ExpenseFixtures.maya, net: ExpenseFixtures.eur(-1_450), pendingSettlementId: "s-1"))
        MemberBalanceRow(balance: MemberBalance(user: ExpenseFixtures.anna, net: ExpenseFixtures.eur(0), pendingSettlementId: nil))
    }
}
