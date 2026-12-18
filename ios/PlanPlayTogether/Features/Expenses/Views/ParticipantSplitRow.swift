import SwiftUI

/// A member in the expense form's split: picked or not, and their part, as the split type wants it (computed for
/// EQUAL, typed for EXACT, a weight for SHARES).
struct ParticipantSplitRow: View {
    let user: UserSummary
    let isMe: Bool
    let isPicked: Bool
    let isPickable: Bool
    let splitType: SplitType
    /// The share as it will be computed, when known.
    let share: Money?
    let planCurrency: String
    @Binding var exactText: String
    @Binding var shares: Int
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                HStack(spacing: 10) {
                    Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isPicked ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    AvatarView(user: user, size: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(isMe ? String(localized: "You") : user.name)
                            .foregroundStyle(.primary)
                        if user.isFormerMember {
                            Text("Left the plan").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(!isPickable && !isPicked)
            .accessibilityAddTraits(isPicked ? .isSelected : [])

            Spacer(minLength: 4)

            if isPicked {
                switch splitType {
                case .equal:
                    if let share { MoneyText(share).foregroundStyle(.secondary) }
                case .exact:
                    TextField("0", text: $exactText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 110)
                        .accessibilityLabel("Amount for \(user.name) in \(planCurrency)")
                case .shares:
                    Stepper(value: $shares, in: 1...ExpenseDraft.maxShares) {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("×\(shares)").monospacedDigit()
                            if let share { MoneyText(share).font(.caption).foregroundStyle(.secondary) }
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .fixedSize()
                }
            }
        }
    }
}

#Preview {
    @Previewable @State var text = "12.50"
    @Previewable @State var shares = 2
    List {
        ParticipantSplitRow(
            user: ExpenseFixtures.anna, isMe: true, isPicked: true, isPickable: true, splitType: .equal,
            share: ExpenseFixtures.eur(3_200), planCurrency: "EUR", exactText: $text, shares: $shares, onToggle: {})
        ParticipantSplitRow(
            user: ExpenseFixtures.ben, isMe: false, isPicked: true, isPickable: true, splitType: .exact,
            share: nil, planCurrency: "EUR", exactText: $text, shares: $shares, onToggle: {})
        ParticipantSplitRow(
            user: ExpenseFixtures.maya, isMe: false, isPicked: true, isPickable: true, splitType: .shares,
            share: ExpenseFixtures.eur(1_920), planCurrency: "EUR", exactText: $text, shares: $shares, onToggle: {})
        ParticipantSplitRow(
            user: ExpenseFixtures.maya, isMe: false, isPicked: false, isPickable: true, splitType: .equal,
            share: nil, planCurrency: "EUR", exactText: $text, shares: $shares, onToggle: {})
    }
}
