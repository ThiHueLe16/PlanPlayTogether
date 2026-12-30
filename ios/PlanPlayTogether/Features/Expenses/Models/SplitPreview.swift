/// Each participant's share before saving, computed as the server's `SplitCalculator` does (contract §8):
/// participants in canonical user-id order (lower-case UUID text); EQUAL gives leftover units one each to the
/// first; SHARES uses the largest remainder, ties by that order; EXACT takes the amounts as given. A preview only:
/// the saved expense's splits are the server's.
enum SplitPreview {
    /// Shares by user id, or `nil` when they can't be worked out yet (no one picked, a missing amount or weight).
    static func shares(
        total: Int64, type: SplitType, participants: [ExpenseParticipantBody]
    ) -> [String: Int64]? {
        guard total > 0, !participants.isEmpty else { return nil }
        let ordered = participants.sorted { $0.userId.lowercased() < $1.userId.lowercased() }
        switch type {
        case .equal:
            let count = Int64(ordered.count)
            let base = total / count
            let leftover = total % count
            return Dictionary(uniqueKeysWithValues: ordered.enumerated().map { index, participant in
                (participant.userId, base + (Int64(index) < leftover ? 1 : 0))
            })
        case .exact:
            var result: [String: Int64] = [:]
            for participant in ordered {
                guard let amount = participant.amountMinor, amount >= 0 else { return nil }
                result[participant.userId] = amount
            }
            return result
        case .shares:
            return byShares(total: total, ordered: ordered)
        }
    }

    private static func byShares(total: Int64, ordered: [ExpenseParticipantBody]) -> [String: Int64]? {
        var weights: [Int64] = []
        for participant in ordered {
            guard let shares = participant.shares, shares >= 1 else { return nil }
            weights.append(Int64(shares))
        }
        let totalWeight = weights.reduce(0, +)
        var parts: [Int64] = []
        var remainders: [Int64] = []
        for weight in weights {
            let (product, overflow) = total.multipliedReportingOverflow(by: weight)
            guard !overflow else { return nil }
            parts.append(product / totalWeight)
            remainders.append(product % totalWeight)
        }
        let leftover = total - parts.reduce(0, +)
        // Largest remainder first; ties keep the canonical order.
        let byRemainder = remainders.indices.sorted { a, b in
            remainders[a] != remainders[b] ? remainders[a] > remainders[b] : a < b
        }
        for index in byRemainder.prefix(Int(leftover)) {
            parts[index] += 1
        }
        return Dictionary(uniqueKeysWithValues: zip(ordered.map(\.userId), parts))
    }
}
