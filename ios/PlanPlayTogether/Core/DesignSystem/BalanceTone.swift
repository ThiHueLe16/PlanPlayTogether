import SwiftUI

/// How a balance reads from the signed-in user's side: owed to me (green), I owe (red) or settled (grey).
enum BalanceTone: Hashable, Sendable {
    case owedToMe
    case iOwe
    case settled

    /// `amountMinor > 0` means the other person owes me (contract §8, balances `net`).
    init(_ balance: Money) {
        if balance.isPositive {
            self = .owedToMe
        } else if balance.isNegative {
            self = .iOwe
        } else {
            self = .settled
        }
    }

    /// Says in words what the colour says: never colour alone.
    var caption: String {
        switch self {
        case .owedToMe: String(localized: "You're owed")
        case .iOwe: String(localized: "You owe")
        case .settled: String(localized: "Settled")
        }
    }

    var color: Color {
        switch self {
        case .owedToMe: .green
        case .iOwe: .red
        case .settled: .secondary
        }
    }
}
