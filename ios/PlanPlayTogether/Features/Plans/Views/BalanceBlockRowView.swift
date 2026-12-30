import SwiftUI

/// One open balance that keeps someone in a plan: with whom, how much, and whether a payment still waits.
struct BalanceBlockRowView: View {
    let block: MemberBalanceBlock
    /// The balance is mine; else that of the member being removed.
    let isAboutMe: Bool

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(user: block.with, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(block.with.name)
                Text(caption)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !block.net.isZero {
                if isAboutMe {
                    MoneyText(block.net, style: .balance).bold()
                } else {
                    MoneyText(block.net.magnitude).bold()
                }
            }
        }
    }

    private var caption: String {
        let waiting = block.pendingSettlementId != nil
        if block.net.isZero {
            return String(localized: "A payment waits for confirmation")
        }
        let owed = switch (isAboutMe, block.net.isPositive) {
        case (true, true): String(localized: "Owes you")
        case (true, false): String(localized: "You owe them")
        case (false, true): String(localized: "Owes this member")
        case (false, false): String(localized: "Is owed by this member")
        }
        return waiting ? owed + " · " + String(localized: "a payment waits for confirmation") : owed
    }
}

#Preview {
    List {
        ForEach(PlanFixtures.balanceBlocks) { BalanceBlockRowView(block: $0, isAboutMe: true) }
        ForEach(PlanFixtures.balanceBlocks) { BalanceBlockRowView(block: $0, isAboutMe: false) }
    }
}
