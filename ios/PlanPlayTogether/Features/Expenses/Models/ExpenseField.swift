/// A part of the expense form a problem can be shown on.
enum ExpenseField: Hashable, Sendable {
    case title
    case amount
    case currency
    case rate
    case paidBy
    case participants
    /// The split's amounts or shares.
    case split
    case event
    case receipt

    /// The field a server `fieldErrors` entry names (contract §8), e.g. `original.amountMinor`, `fx.rate`,
    /// `participants[2].amountMinor`.
    init?(serverField name: String) {
        switch name {
        case "title": self = .title
        case "original", "original.amountMinor": self = .amount
        case "original.currency": self = .currency
        case "fx", "fx.rate", "fx.asOf", "fx.source": self = .rate
        case "paidBy": self = .paidBy
        case "participants": self = .participants
        case "splitType": self = .split
        case "eventId": self = .event
        case "receiptMediaId": self = .receipt
        default:
            guard name.hasPrefix("participants[") else { return nil }
            self = .split
        }
    }
}
