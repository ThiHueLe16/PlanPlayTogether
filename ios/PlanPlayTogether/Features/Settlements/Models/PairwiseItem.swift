import Foundation

/// One line behind a pairwise balance: an expense one of us paid and the other shares, or a confirmed payment
/// between us. `effect` is signed from my side: + they owe me more (or I paid them), − the other way.
struct PairwiseItem: Decodable, Hashable, Sendable, Identifiable {
    let type: PairwiseItemType
    let itemId: String
    /// The expense's title, or a payment's note.
    let title: String?
    /// When the expense was added, or when the payment was confirmed.
    let date: Date
    let effect: Money

    init(type: PairwiseItemType, id: String, title: String?, date: Date, effect: Money) {
        self.type = type
        self.itemId = id
        self.title = title
        self.date = date
        self.effect = effect
    }

    /// Unique in the list even if an expense and a payment shared an id.
    var id: String { "\(type.rawValue)-\(itemId)" }

    private enum CodingKeys: String, CodingKey {
        case type, itemId = "id", title, date, effect
    }
}
