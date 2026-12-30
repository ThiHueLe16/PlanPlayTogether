import SwiftUI

/// Shows `Money` in the user's locale. The only way views print amounts.
struct MoneyText: View {
    enum Style: Hashable, Sendable {
        /// A plain amount: "€12.50", "−€3.00".
        case amount
        /// A balance seen from me: unsigned amount, green when owed to me, red when I owe, grey when settled.
        case balance
    }

    @Environment(\.locale) private var locale

    private let money: Money
    private let style: Style

    init(_ money: Money, style: Style = .amount) {
        self.money = money
        self.style = style
    }

    var body: some View {
        let formatter = MoneyFormatter(locale: locale)
        switch style {
        case .amount:
            Text(formatter.string(from: money))
                .monospacedDigit()
        case .balance:
            let tone = BalanceTone(money)
            let amount = formatter.string(from: money, sign: .never)
            Text(amount)
                .monospacedDigit()
                .foregroundStyle(tone.color)
                .accessibilityLabel(Self.balanceLabel(tone: tone, amount: amount))
        }
    }

    private static func balanceLabel(tone: BalanceTone, amount: String) -> String {
        switch tone {
        case .owedToMe: String(localized: "owed to you \(amount)")
        case .iOwe: String(localized: "you owe \(amount)")
        case .settled: String(localized: "settled")
        }
    }
}

#Preview {
    List {
        LabeledContent("Dinner") { MoneyText(Money(amountMinor: 9_600, currency: "EUR")) }
        LabeledContent("Ramen") { MoneyText(Money(amountMinor: 3_000, currency: "JPY")) }
        LabeledContent("Ben owes you") { MoneyText(Money(amountMinor: 2_200, currency: "EUR"), style: .balance) }
        LabeledContent("You owe Anna") { MoneyText(Money(amountMinor: -1_450, currency: "EUR"), style: .balance) }
        LabeledContent("Maya") { MoneyText(Money(amountMinor: 0, currency: "EUR"), style: .balance) }
    }
}
