import Foundation

/// What the "settle up" form holds, as typed, and the rules it is checked against before sending (contract §8):
/// an amount in the plan currency, more than 0 and at most what I owe; a proof screenshot; a note of at most 500
/// characters (trimmed, newlines allowed, blank = none).
struct SettlementDraft: Hashable, Sendable {
    static let maxNoteLength = 500

    var amountText: String
    var note = ""
    /// The uploaded screenshot; `nil` = none yet.
    var proofMediaId: String?

    /// Starts at the whole debt: paying it all is the usual case.
    init(owed: Money) {
        amountText = AmountFieldText.plain(owed.magnitude)
    }

    func amount(currency: String, locale: Locale) -> Money? {
        try? MoneyParser.money(from: amountText, currency: currency, locale: locale)
    }

    /// The note as sent: trimmed, `nil` when blank.
    var trimmedNote: String? {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// - Parameter owed: what I owe the other person now (its magnitude is used).
    func problems(owed: Money, locale: Locale) -> [SettlementField: String] {
        var problems: [SettlementField: String] = [:]
        let currency = owed.currency
        do {
            let minor = try MoneyParser.minorUnits(from: amountText, currency: currency, locale: locale)
            let limit = owed.magnitude
            if minor == 0 {
                problems[.amount] = String(localized: "The amount must be more than 0.")
            } else if minor > limit.amountMinor {
                let most = MoneyFormatter(locale: locale).string(from: limit)
                problems[.amount] = limit.isZero
                    ? String(localized: "You don't owe anything here any more.")
                    : String(localized: "You owe \(most) at most.")
            }
        } catch {
            problems[.amount] = AmountFieldText.problem(for: error, currency: currency)
        }
        if proofMediaId == nil {
            problems[.proof] = String(localized: "Add a screenshot that shows the payment.")
        }
        if let note = trimmedNote, note.unicodeScalars.count > Self.maxNoteLength {
            problems[.note] = String(localized: "At most \(Self.maxNoteLength) characters.")
        }
        return problems
    }

    /// The body to send, once the draft has no problems.
    func body(toUserId: String, owed: Money, locale: Locale) -> CreateSettlementBody? {
        guard problems(owed: owed, locale: locale).isEmpty,
              let amount = amount(currency: owed.currency, locale: locale),
              let proofMediaId else { return nil }
        return CreateSettlementBody(toUserId: toUserId, amount: amount, proofMediaId: proofMediaId, note: trimmedNote)
    }
}
