import Foundation
import Testing
@testable import PlanPlayTogether

struct SettlementWireFormatTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONCoding.decoder().decode(type, from: Data(json.utf8))
    }

    private func encode(_ value: some Encodable) throws -> String {
        String(decoding: try JSONCoding.encoder().encode(value), as: UTF8.self)
    }

    @Test func decodesARejectedSettlement() throws {
        let settlement = try decode(Settlement.self, """
        {"id": "s-1", "from": {"id": "u-b", "displayName": "Ben", "isFormerMember": false},
         "to": {"id": "u-a", "displayName": "Anna", "isFormerMember": true},
         "amount": {"amountMinor": 2000, "currency": "EUR"}, "proofUrl": "https://s3.example.com/p?sig=secret",
         "note": "Dinner", "status": "REJECTED", "rejectReason": "Nothing arrived",
         "createdAt": "2026-12-16T18:00:00.123456Z", "decidedAt": "2026-12-16T19:00:00Z", "version": 2}
        """)

        #expect(settlement.status == .rejected)
        #expect(!settlement.isPending)
        #expect(settlement.amount == Money(amountMinor: 2_000, currency: "EUR"))
        #expect(settlement.rejectReason == "Nothing arrived")
        #expect(settlement.to.isFormerMember)
        #expect(settlement.decidedAt != nil)
        #expect(settlement.version == 2)
    }

    @Test func decodesAPendingSettlementWithoutOptionalFields() throws {
        let settlement = try decode(Settlement.self, """
        {"id": "s-1", "from": {"id": "u-b", "isFormerMember": false}, "to": {"id": "u-a", "isFormerMember": false},
         "amount": {"amountMinor": 500, "currency": "JPY"}, "proofUrl": "https://s3.example.com/p",
         "status": "PENDING_CONFIRMATION", "createdAt": "2026-12-16T18:00:00Z", "version": 0}
        """)

        #expect(settlement.isPending)
        #expect(settlement.note == nil)
        #expect(settlement.rejectReason == nil)
        #expect(settlement.decidedAt == nil)
    }

    @Test func aStatusAddedLaterStillDecodes() throws {
        let settlement = try decode(Settlement.self, """
        {"id": "s-1", "from": {"id": "u-b", "isFormerMember": false}, "to": {"id": "u-a", "isFormerMember": false},
         "amount": {"amountMinor": 500, "currency": "EUR"}, "proofUrl": "https://s3.example.com/p",
         "status": "DISPUTED", "createdAt": "2026-12-16T18:00:00Z", "version": 0}
        """)

        #expect(settlement.status.rawValue == "DISPUTED")
        #expect(!settlement.isPending)
    }

    @Test func neverPrintsTheProofUrl() throws {
        let settlement = try decode(Settlement.self, """
        {"id": "s-1", "from": {"id": "u-b", "isFormerMember": false}, "to": {"id": "u-a", "isFormerMember": false},
         "amount": {"amountMinor": 500, "currency": "EUR"}, "proofUrl": "https://s3.example.com/p?sig=secret",
         "status": "CONFIRMED", "createdAt": "2026-12-16T18:00:00Z", "version": 1}
        """)

        #expect(!String(describing: settlement).contains("secret"))
        #expect(!String(reflecting: settlement).contains("secret"))
        #expect(!"\(settlement)".contains("s3.example.com"))
        var dumped = ""
        dump(settlement, to: &dumped)
        #expect(!dumped.contains("secret"))
        #expect(dumped.contains("s-1"))
    }

    @Test func decodesAPairwiseBalance() throws {
        let pair = try decode(PairwiseBalance.self, """
        {"with": {"id": "u-m", "displayName": "Maya", "isFormerMember": false},
         "net": {"amountMinor": -1450, "currency": "EUR"},
         "items": [{"type": "SETTLEMENT", "id": "s-1", "title": "Coffee", "date": "2026-12-17T10:00:00Z",
                    "effect": {"amountMinor": 500, "currency": "EUR"}},
                   {"type": "EXPENSE", "id": "e-1", "date": "2026-12-16T10:00:00Z",
                    "effect": {"amountMinor": -1950, "currency": "EUR"}}]}
        """)

        #expect(pair.with.id == "u-m")
        #expect(pair.net.amountMinor == -1_450)
        #expect(pair.items.map(\.type) == [.settlement, .expense])
        #expect(pair.items[1].itemId == "e-1")
        #expect(pair.items[1].title == nil)
        #expect(pair.items.map(\.effect.amountMinor).reduce(0, +) == pair.net.amountMinor)
        #expect(Set(pair.items.map(\.id)).count == 2)
    }

    @Test func encodesASettlementWithoutABlankNote() throws {
        let body = CreateSettlementBody(
            toUserId: "u-m", amount: Money(amountMinor: 1_450, currency: "EUR"), proofMediaId: "md-1", note: nil)

        #expect(try encode(body)
            == #"{"amount":{"amountMinor":1450,"currency":"EUR"},"proofMediaId":"md-1","toUserId":"u-m"}"#)
    }

    @Test func encodesANoteAndARejection() throws {
        let body = CreateSettlementBody(
            toUserId: "u-m", amount: Money(amountMinor: 3_000, currency: "JPY"), proofMediaId: "md-1", note: "Ramen")

        #expect(try encode(body)
            == #"{"amount":{"amountMinor":3000,"currency":"JPY"},"note":"Ramen","proofMediaId":"md-1","toUserId":"u-m"}"#)
        #expect(try encode(RejectSettlementBody(reason: "Not received")) == #"{"reason":"Not received"}"#)
    }

    @Test func endpointsFollowTheContract() throws {
        let key = IdempotencyKey("k-1")

        #expect(SettlementEndpoints.pairwise(planId: "p", userId: "u").path == "/plans/p/balances/with/u")

        let list = SettlementEndpoints.settlements(
            planId: "p", status: .pendingConfirmation, page: PageRequest(cursor: "c", limit: 100))
        #expect(list.path == "/plans/p/settlements")
        #expect(list.query.contains(URLQueryItem(name: "status", value: "PENDING_CONFIRMATION")))
        #expect(list.query.contains(URLQueryItem(name: "cursor", value: "c")))
        let all = SettlementEndpoints.settlements(planId: "p", status: nil, page: PageRequest())
        #expect(!all.query.contains { $0.name == "status" })

        let create = SettlementEndpoints.create(
            planId: "p", CreateSettlementBody(
                toUserId: "u", amount: Money(amountMinor: 1, currency: "EUR"), proofMediaId: "m", note: nil),
            idempotencyKey: key)
        #expect(create.method == .post)
        #expect(create.path == "/plans/p/settlements")
        #expect(create.idempotencyKey == key)

        let confirm = SettlementEndpoints.confirm(id: "s", idempotencyKey: key)
        #expect(confirm.path == "/settlements/s/confirm")
        #expect(confirm.idempotencyKey == key)
        #expect(confirm.body == nil)

        let reject = SettlementEndpoints.reject(id: "s", RejectSettlementBody(reason: "r"), idempotencyKey: key)
        #expect(reject.path == "/settlements/s/reject")
        #expect(reject.idempotencyKey == key)

        let cancel = SettlementEndpoints.cancel(id: "s")
        #expect(cancel.method == .post)
        #expect(cancel.path == "/settlements/s/cancel")
        #expect(cancel.idempotencyKey == nil)   // the contract has no key on cancel
    }

    @Test func aPaymentIsBetweenTwoPeopleInEitherDirection() {
        let pending = SettlementFixtures.pendingFromBen

        #expect(pending.isBetween(SettlementTestData.anna, and: SettlementTestData.ben))
        #expect(pending.isBetween(SettlementTestData.ben.uppercased(), and: SettlementTestData.anna))
        #expect(!pending.isBetween(SettlementTestData.anna, and: SettlementTestData.maya))
        #expect(pending.isFrom(SettlementTestData.ben))
        #expect(pending.isTo(SettlementTestData.anna))
        #expect(!pending.isTo(nil))
    }
}
