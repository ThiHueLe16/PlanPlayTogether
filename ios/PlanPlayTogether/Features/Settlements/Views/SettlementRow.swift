import SwiftUI

/// A payment in a list: who paid whom ("Ben Okafor paid you"), how much, and where it stands.
struct SettlementRow: View {
    let settlement: Settlement
    /// "You" instead of my name.
    let myId: String?
    /// Shows a chevron: the row opens the payment.
    var opens = false

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(user: settlement.isFrom(myId) ? settlement.to : settlement.from, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .lineLimit(2)
                Label(settlement.status.label, systemImage: statusSymbol)
                    .font(.caption)
                    .foregroundStyle(statusColor)
                Text(settlement.createdAt.formatted(.dateTime.day().month().hour().minute()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            MoneyText(settlement.amount)
                .font(.body.weight(.semibold))
            if opens {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var headline: String {
        if settlement.isFrom(myId) { return String(localized: "You paid \(settlement.to.name)") }
        if settlement.isTo(myId) { return String(localized: "\(settlement.from.name) paid you") }
        return String(localized: "\(settlement.from.name) paid \(settlement.to.name)")
    }

    private var statusSymbol: String {
        switch settlement.status {
        case .pendingConfirmation: "hourglass"
        case .confirmed: "checkmark.circle"
        case .rejected: "xmark.circle"
        default: "minus.circle"
        }
    }

    private var statusColor: Color {
        switch settlement.status {
        case .pendingConfirmation: .orange
        case .confirmed: .green
        case .rejected: .red
        default: .secondary
        }
    }
}

#Preview {
    List {
        ForEach(SettlementFixtures.page.items) { SettlementRow(settlement: $0, myId: SettlementFixtures.anna.id, opens: true) }
    }
}
