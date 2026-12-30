/// A field of the "settle up" form that a problem can be shown under.
enum SettlementField: Hashable, Sendable {
    case amount
    case proof
    case note

    /// The form field a server field error is about (`amount.amountMinor`, `proofMediaId`, `note` …).
    init?(serverField: String) {
        if serverField == "amount" || serverField.hasPrefix("amount.") {
            self = .amount
        } else if serverField == "proofMediaId" {
            self = .proof
        } else if serverField == "note" {
            self = .note
        } else {
            return nil
        }
    }
}
