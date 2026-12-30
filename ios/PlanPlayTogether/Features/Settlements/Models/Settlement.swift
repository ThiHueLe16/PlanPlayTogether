import Foundation

/// A payment from a debtor (`from`) to a creditor (`to`), with a screenshot as proof (contract §8). It reduces their
/// balance only once the creditor confirms it. `proofUrl` is a short-lived signed URL: show it, never store or log it.
struct Settlement: Decodable, Hashable, Sendable, Identifiable, CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable {
    let id: String
    let from: UserSummary
    let to: UserSummary
    let amount: Money
    let proofUrl: URL?
    let note: String?
    let status: SettlementStatus
    /// Why the creditor rejected it (only when `REJECTED`).
    let rejectReason: String?
    let createdAt: Date
    /// When it stopped being pending.
    let decidedAt: Date?
    let version: Int

    init(
        id: String, from: UserSummary, to: UserSummary, amount: Money, proofUrl: URL?, note: String? = nil,
        status: SettlementStatus, rejectReason: String? = nil, createdAt: Date, decidedAt: Date? = nil, version: Int = 0
    ) {
        self.id = id
        self.from = from
        self.to = to
        self.amount = amount
        self.proofUrl = proofUrl
        self.note = note
        self.status = status
        self.rejectReason = rejectReason
        self.createdAt = createdAt
        self.decidedAt = decidedAt
        self.version = version
    }

    var isPending: Bool { status == .pendingConfirmation }

    /// Whether it is between `userId` and `otherId`, in either direction (ids compared case-insensitively).
    func isBetween(_ userId: String, and otherId: String) -> Bool {
        let a = userId.lowercased()
        let b = otherId.lowercased()
        let from = from.id.lowercased()
        let to = to.id.lowercased()
        return (from == a && to == b) || (from == b && to == a)
    }

    func isFrom(_ userId: String?) -> Bool {
        userId?.lowercased() == from.id.lowercased()
    }

    func isTo(_ userId: String?) -> Bool {
        userId?.lowercased() == to.id.lowercased()
    }

    var description: String {
        "Settlement(id: \(id), status: \(status.rawValue), amount: \(amount.amountMinor) \(amount.currency)"
            + (proofUrl == nil ? ")" : ", <proof url redacted>)")
    }

    var debugDescription: String { description }

    /// What `dump` and the debugger show: everything but the proof URL.
    var customMirror: Mirror {
        Mirror(self, children: [
            "id": id, "from": from.id, "to": to.id, "amount": amount, "status": status.rawValue, "version": version,
        ], displayStyle: .struct)
    }
}
