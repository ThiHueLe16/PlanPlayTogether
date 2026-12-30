import SwiftUI

/// One person in "who paid what": their part of the costs, what they paid so far (and how), what they still have
/// to pay and to whom, what they get back and from whom (red / green in my own section only), and the same in one
/// plain sentence.
struct PersonSpendingSection: View {
    let person: PersonSpending
    let isMe: Bool

    @Environment(\.locale) private var locale

    var body: some View {
        Section {
            header
            paidRows
            openRows
        } footer: {
            Text(sentence)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            AvatarView(user: person.user, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline)
                if person.user.isFormerMember {
                    Text("Left the plan").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                MoneyText(person.share).font(.title3.bold())
                Text(isMe ? "your part" : "their part").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("spending-person-\(person.user.id)")
    }

    @ViewBuilder
    private var paidRows: some View {
        let movedMoney = !person.paymentsSent.isZero || !person.paymentsReceived.isZero
        LabeledContent("Paid for expenses") { MoneyText(person.paidForExpenses) }
        if !person.paymentsSent.isZero {
            LabeledContent("Paid back to friends") { signed("+", person.paymentsSent) }
        }
        if !person.paymentsReceived.isZero {
            LabeledContent(isMe ? "Friends paid you back" : "Friends paid them back") {
                signed("−", person.paymentsReceived)
            }
        }
        if movedMoney {
            LabeledContent {
                MoneyText(person.paidSoFar).fontWeight(.semibold)
            } label: {
                Text("Paid so far").fontWeight(.semibold)
            }
        }
    }

    @ViewBuilder
    private var openRows: some View {
        if person.isSettled {
            Label(isMe ? "You're all square" : "All square", systemImage: "checkmark.seal")
                .foregroundStyle(BalanceTone.settled.color)
        }
        if !person.stillToPay.isZero {
            debts(title: "Still to pay", total: person.stillToPay, list: person.owes, color: tone(.iOwe)) {
                String(localized: "to \($0)")
            }
        }
        if !person.toGetBack.isZero {
            debts(title: "Gets back", total: person.toGetBack, list: person.owedBy, color: tone(.owedToMe)) {
                String(localized: "from \($0)")
            }
        }
    }

    /// Red and green are always seen from me (I owe / owed to me): only my own section is coloured; other people's
    /// say it in words.
    private func tone(_ tone: BalanceTone) -> Color {
        isMe ? tone.color : .primary
    }

    private func debts(
        title: LocalizedStringKey, total: Money, list: [SpendingDebt], color: Color, line: @escaping (String) -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).fontWeight(.semibold)
                Spacer()
                MoneyText(total).fontWeight(.semibold)
            }
            .foregroundStyle(color)
            ForEach(list) { debt in
                HStack {
                    Text(line(debt.person.name))
                    Spacer()
                    MoneyText(debt.amount)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func signed(_ sign: String, _ money: Money) -> some View {
        HStack(spacing: 2) {
            Text(verbatim: sign)
            MoneyText(money)
        }
    }

    private var name: String { isMe ? String(localized: "You") : person.user.name }

    /// What the numbers say, in one sentence ("Your part is €83.50. You paid €101.00 so far, still have to pay
    /// €14.50 and get back €32.00.").
    private var sentence: String {
        let formatter = MoneyFormatter(locale: locale)
        let share = formatter.string(from: person.share)
        let paid = formatter.string(from: person.paidSoFar)
        let pay = formatter.string(from: person.stillToPay)
        let back = formatter.string(from: person.toGetBack)
        let who = person.user.name
        switch (person.stillToPay.isZero, person.toGetBack.isZero, isMe) {
        case (true, true, true): return String(localized: "Your part is \(share). You paid \(paid), so you're all square.")
        case (true, true, false): return String(localized: "\(who)'s part is \(share). They paid \(paid), so they're all square.")
        case (false, true, true): return String(localized: "Your part is \(share). You paid \(paid) so far and still have to pay \(pay).")
        case (false, true, false): return String(localized: "\(who)'s part is \(share). They paid \(paid) so far and still have to pay \(pay).")
        case (true, false, true): return String(localized: "Your part is \(share). You paid \(paid), so you get \(back) back.")
        case (true, false, false): return String(localized: "\(who)'s part is \(share). They paid \(paid), so they get \(back) back.")
        case (false, false, true): return String(localized: "Your part is \(share). You paid \(paid) so far, still have to pay \(pay) and get \(back) back.")
        case (false, false, false): return String(localized: "\(who)'s part is \(share). They paid \(paid) so far, still have to pay \(pay) and get \(back) back.")
        }
    }
}

#Preview {
    List {
        PersonSpendingSection(person: ExpenseFixtures.spending.members[0], isMe: true)
        PersonSpendingSection(person: ExpenseFixtures.spending.members[1], isMe: false)
        PersonSpendingSection(person: ExpenseFixtures.spending.members[2], isMe: false)
        PersonSpendingSection(person: ExpenseFixtures.settledPerson, isMe: false)
    }
}
