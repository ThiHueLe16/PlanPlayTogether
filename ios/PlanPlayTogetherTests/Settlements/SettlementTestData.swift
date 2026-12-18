import Foundation
@testable import PlanPlayTogether

/// Helpers for the payment tests. Anna is "me".
enum SettlementTestData {
    static let en = Locale(identifier: "en_US")
    static let de = Locale(identifier: "de_DE")
    static var anna: String { SettlementFixtures.anna.id }
    static var ben: String { SettlementFixtures.ben.id }
    static var maya: String { SettlementFixtures.maya.id }

    static func services(
        repository: MockSettlementsRepository = MockSettlementsRepository(), me: String? = SettlementFixtures.anna.id,
        uploader: MockMediaUploader = MockMediaUploader(), realtime: FakeRealtimeClient = FakeRealtimeClient()
    ) -> SettlementServices {
        SettlementServices(repository: repository, realtime: realtime, currentUser: MockCurrentUser(id: me), uploader: uploader)
    }

    /// I paid Maya €10.00; she hasn't confirmed yet.
    static let pendingToMaya = Settlement(
        id: "s-mine", from: SettlementFixtures.anna, to: SettlementFixtures.maya, amount: SettlementFixtures.eur(1_000),
        proofUrl: SettlementFixtures.proofUrl, status: .pendingConfirmation,
        createdAt: Date(timeIntervalSince1970: 1_797_600_000))

    static func sent(_ body: CreateSettlementBody) -> Settlement {
        Settlement(
            id: "s-new", from: SettlementFixtures.anna, to: SettlementFixtures.maya, amount: body.amount,
            proofUrl: SettlementFixtures.proofUrl, note: body.note, status: .pendingConfirmation,
            createdAt: Date(timeIntervalSince1970: 1_797_600_000))
    }

    static func decided(_ base: Settlement, as status: SettlementStatus, reason: String? = nil) -> Settlement {
        Settlement(
            id: base.id, from: base.from, to: base.to, amount: base.amount, proofUrl: base.proofUrl, note: base.note,
            status: status, rejectReason: reason, createdAt: base.createdAt,
            decidedAt: base.createdAt.addingTimeInterval(60), version: base.version + 1)
    }

    static func pair(net: Int64, with user: UserSummary = SettlementFixtures.maya) -> PairwiseBalance {
        PairwiseBalance(with: user, net: SettlementFixtures.eur(net), items: [])
    }
}
