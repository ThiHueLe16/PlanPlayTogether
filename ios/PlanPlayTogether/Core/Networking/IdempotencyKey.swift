import Foundation

/// The `Idempotency-Key` of one user action (contract §1).
///
/// Create it once when the user starts the action (e.g. opens the "add expense" sheet) and reuse it for every retry
/// of that action, so a retry after a lost answer replays the first result instead of creating a duplicate.
struct IdempotencyKey: Hashable, Sendable {
    let value: String

    init() {
        value = UUID().uuidString.lowercased()
    }

    init(_ value: String) {
        self.value = value
    }
}
