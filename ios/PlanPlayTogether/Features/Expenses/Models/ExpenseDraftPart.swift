/// The parts of an expense a form edit can change independently; on a version conflict the parts the user
/// changed are put on top of the newer version.
enum ExpenseDraftPart: Hashable, Sendable, CaseIterable {
    case title
    /// Amount, currency and rate: they only make sense together.
    case money
    case paidBy
    /// Split type, participants, amounts and shares.
    case split
    case event
    case receipt
}
