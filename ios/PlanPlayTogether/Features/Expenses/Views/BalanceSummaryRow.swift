import SwiftUI

/// Where I stand in the plan overall, in words and colour: owed to me green, I owe red, settled grey.
struct BalanceSummaryRow: View {
    let me: MyBalance

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(BalanceTone(me.net).caption)
                    .font(.headline)
                Spacer()
                if !me.net.isZero {
                    MoneyText(me.net, style: .balance)
                        .font(.title3.bold())
                }
            }
            if !me.totalOwedToMe.isZero && !me.totalIOwe.isZero {
                HStack(spacing: 16) {
                    HStack(spacing: 4) {
                        Text("Owed to you")
                        MoneyText(me.totalOwedToMe)
                    }
                    HStack(spacing: 4) {
                        Text("You owe")
                        MoneyText(me.totalIOwe)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    List {
        BalanceSummaryRow(me: ExpenseFixtures.balances.me)
        BalanceSummaryRow(me: MyBalance(
            net: ExpenseFixtures.eur(-1_450), totalOwedToMe: ExpenseFixtures.eur(750),
            totalIOwe: ExpenseFixtures.eur(2_200), members: []))
        BalanceSummaryRow(me: MyBalance(
            net: ExpenseFixtures.eur(0), totalOwedToMe: ExpenseFixtures.eur(0), totalIOwe: ExpenseFixtures.eur(0),
            members: []))
    }
}
