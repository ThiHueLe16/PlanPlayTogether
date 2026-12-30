import Foundation

/// One expense with its split (contract §8 `ExpenseDetail` = `ExpenseSummary` + these fields, flattened).
struct ExpenseDetail: Decodable, Hashable, Sendable, Identifiable, CustomStringConvertible {
    let summary: ExpenseSummary
    let splitType: SplitType
    /// Only the participants; members who didn't share the cost have no row.
    let splits: [ExpenseSplit]
    let receiptMediaId: String?
    /// A short-lived signed URL: show it, never store or log it.
    let receiptUrl: URL?
    let createdBy: UserSummary

    private enum CodingKeys: String, CodingKey {
        case splitType, splits, receiptMediaId, receiptUrl, createdBy
    }

    init(
        summary: ExpenseSummary, splitType: SplitType, splits: [ExpenseSplit], receiptMediaId: String? = nil,
        receiptUrl: URL? = nil, createdBy: UserSummary
    ) {
        self.summary = summary
        self.splitType = splitType
        self.splits = splits
        self.receiptMediaId = receiptMediaId
        self.receiptUrl = receiptUrl
        self.createdBy = createdBy
    }

    init(from decoder: any Decoder) throws {
        summary = try ExpenseSummary(from: decoder)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        splitType = try container.decode(SplitType.self, forKey: .splitType)
        splits = try container.decodeIfPresent([ExpenseSplit].self, forKey: .splits) ?? []
        receiptMediaId = try container.decodeIfPresent(String.self, forKey: .receiptMediaId)
        receiptUrl = try container.decodeIfPresent(URL.self, forKey: .receiptUrl)
        createdBy = try container.decode(UserSummary.self, forKey: .createdBy)
    }

    var id: String { summary.id }

    /// The creator, the payer and the plan's owner may change or delete it.
    func canChange(myId: String?, isOwner: Bool) -> Bool {
        isOwner || (myId != nil && (createdBy.id == myId || summary.paidBy.id == myId))
    }

    /// Someone involved has left the plan: amount, payer and split are locked (contract §8).
    var involvesFormerMember: Bool {
        summary.paidBy.isFormerMember || splits.contains { $0.user.isFormerMember }
    }

    var description: String {
        "ExpenseDetail(id: \(id), splitType: \(splitType.rawValue)\(receiptUrl == nil ? "" : ", <receipt url redacted>"))"
    }
}
