import Foundation

/// "Settle up" was tapped: the sheet opens with the debt of that moment.
struct SettleUpRequest: Identifiable, Hashable, Sendable {
    let id = UUID()
    let owed: Money
}
