import SwiftUI

/// One line behind a pairwise balance: an expense, or a confirmed payment ("You paid Flo", "Flo paid you" with its
/// note), and how it moved the balance from my side (+ green: they owe me more, − red: I owe them more).
struct PairwiseItemRow: View {
    let item: PairwiseItem
    /// The other person of the pair.
    let person: UserSummary
    /// Shows a chevron: the line opens something.
    var opens = false

    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isPayment ? "arrow.left.arrow.right" : "banknote")
                .foregroundStyle(.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .lineLimit(2)
                if isPayment, let note = item.title, !note.isEmpty {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Text("\(kind) · \(item.date.formatted(.dateTime.day().month().year()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(MoneyFormatter(locale: locale).string(from: item.effect, sign: .always))
                .monospacedDigit()
                .foregroundStyle(BalanceTone(item.effect).color)
            if opens {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var isPayment: Bool { item.type == .settlement }

    private var headline: String {
        guard isPayment else {
            if let title = item.title, !title.isEmpty { return title }
            return String(localized: "Expense")
        }
        // From my side, a payment I made counts + (they owe me more, or I owe them less).
        let amount = MoneyFormatter(locale: locale).string(from: item.effect, sign: .never)
        return item.effect.isNegative
            ? String(localized: "\(person.name) paid you \(amount)")
            : String(localized: "You paid \(person.name) \(amount)")
    }

    private var kind: String {
        isPayment ? String(localized: "Payment confirmed") : String(localized: "Expense")
    }
}

#Preview {
    List {
        ForEach(SettlementFixtures.withMaya.items) {
            PairwiseItemRow(item: $0, person: SettlementFixtures.maya, opens: true)
        }
        ForEach(SettlementFixtures.withBen.items) { PairwiseItemRow(item: $0, person: SettlementFixtures.ben) }
    }
}
