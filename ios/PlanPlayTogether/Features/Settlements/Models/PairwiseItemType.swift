/// What a line of a pair's audit trail is (contract §8). A struct so a type added on the server later still decodes.
struct PairwiseItemType: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let expense = PairwiseItemType(rawValue: "EXPENSE")
    /// A confirmed payment.
    static let settlement = PairwiseItemType(rawValue: "SETTLEMENT")
}
