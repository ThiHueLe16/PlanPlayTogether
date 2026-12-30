import Foundation
import Testing
@testable import PlanPlayTogether

struct ExpenseWireFormatTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONCoding.decoder().decode(type, from: Data(json.utf8))
    }

    private func encode(_ value: some Encodable) throws -> String {
        String(decoding: try JSONCoding.encoder().encode(value), as: UTF8.self)
    }

    @Test func decodesAnExpenseDetail() throws {
        let expense = try decode(ExpenseDetail.self, """
        {"id": "e-1", "title": "Ramen", "paidBy": {"id": "u-b", "displayName": "Ben", "isFormerMember": false},
         "amount": {"amountMinor": 1860, "currency": "EUR"}, "original": {"amountMinor": 3000, "currency": "JPY"},
         "fx": {"rate": "0.00620000", "source": "SUGGESTED", "asOf": "2026-12-16T15:00:00Z"},
         "eventId": null, "eventTitle": null, "participantCount": 2,
         "myShare": {"amountMinor": 930, "currency": "EUR"}, "createdAt": "2026-12-16T18:00:00.123456Z", "version": 3,
         "splitType": "SHARES",
         "splits": [{"user": {"id": "u-b", "isFormerMember": false}, "share": {"amountMinor": 930, "currency": "EUR"}, "sharesWeight": 1},
                    {"user": {"id": "u-m", "isFormerMember": true}, "share": {"amountMinor": 930, "currency": "EUR"}, "sharesWeight": 1}],
         "receiptMediaId": "md-1", "receiptUrl": "https://s3.example.com/r?sig=secret",
         "createdBy": {"id": "u-b", "isFormerMember": false}}
        """)

        #expect(expense.summary.fx.rate.string == "0.0062")
        #expect(expense.summary.fx.source == .suggested)
        #expect(expense.summary.isConverted)
        #expect(expense.summary.myShare?.amountMinor == 930)
        #expect(expense.summary.eventId == nil)
        #expect(expense.splitType == .shares)
        #expect(expense.splits.map(\.sharesWeight) == [1, 1])
        #expect(expense.involvesFormerMember)
        #expect(!String(describing: expense).contains("secret"))
    }

    @Test func decodesBalances() throws {
        let balances = try decode(Balances.self, """
        {"currency": "EUR",
         "me": {"net": {"amountMinor": 750, "currency": "EUR"}, "totalOwedToMe": {"amountMinor": 2200, "currency": "EUR"},
                "totalIOwe": {"amountMinor": 1450, "currency": "EUR"},
                "members": [{"user": {"id": "u-b", "isFormerMember": false}, "net": {"amountMinor": 2200, "currency": "EUR"}},
                            {"user": {"id": "u-a", "isFormerMember": false}, "net": {"amountMinor": -1450, "currency": "EUR"}, "pendingSettlementId": "s-1"}]},
         "groupPairs": [{"from": {"id": "u-a", "isFormerMember": false}, "to": {"id": "u-m", "isFormerMember": false}, "amount": {"amountMinor": 500, "currency": "EUR"}}]}
        """)

        #expect(balances.me.net.amountMinor == 750)
        #expect(balances.me.members[1].pendingSettlementId == "s-1")
        #expect(balances.groupPairs.first?.amount.amountMinor == 500)
    }

    @Test func encodesBodiesWithRatesAsStrings() throws {
        let body = ExpenseBody(
            title: "Ramen", eventId: nil, paidBy: "u-b", original: Money(amountMinor: 3_000, currency: "JPY"),
            fx: FxSnapshot(rate: try ExchangeRate(string: "0.0062"), source: .manual), splitType: .exact,
            participants: [ExpenseParticipantBody(userId: "u-b", amountMinor: 1_860)], receiptMediaId: nil, version: 2)

        #expect(try encode(body) == #"{"fx":{"rate":"0.0062","source":"MANUAL"},"original":{"amountMinor":3000,"currency":"JPY"},"paidBy":"u-b","participants":[{"amountMinor":1860,"userId":"u-b"}],"splitType":"EXACT","title":"Ramen","version":2}"#)
    }

    @Test func readsEventChoicesFromTheItinerary() throws {
        let options = try decode(ExpenseEventOptions.self, """
        {"days": [{"date": "2026-12-18", "events": [{"id": "ev-1", "title": "Dinner", "dayDate": "2026-12-18", "everyoneGoing": true}]},
                  {"date": "2026-12-19", "events": []}],
         "ideas": [{"id": "ev-2", "title": "Surf lesson", "dayDate": null}]}
        """)

        #expect(options.events.map(\.id) == ["ev-1", "ev-2"])
        #expect(options.events[1].dayDate == nil)
    }

    @Test func endpointsMatchTheContract() {
        let list = ExpenseEndpoints.expenses(planId: "p", eventId: "ev", page: PageRequest(cursor: "c", limit: 30))
        #expect(list.path == "/plans/p/expenses")
        #expect(list.query.contains(URLQueryItem(name: "eventId", value: "ev")))

        let key = IdempotencyKey("k-1")
        let create = ExpenseEndpoints.create(planId: "p", ExpenseTestData.draft().body(planCurrency: "EUR", locale: ExpenseTestData.en)!, idempotencyKey: key)
        #expect(create.method == .post)
        #expect(create.idempotencyKey == key)

        #expect(ExpenseEndpoints.update(id: "e", ExpenseTestData.draft().body(planCurrency: "EUR", locale: ExpenseTestData.en)!).method == .patch)
        #expect(ExpenseEndpoints.delete(id: "e").path == "/expenses/e")
        #expect(ExpenseEndpoints.balances(planId: "p").path == "/plans/p/balances")
        let rate = ExpenseEndpoints.suggestedRate(from: "JPY", to: "EUR")
        #expect(rate.path == "/fx/suggested-rate")
        #expect(rate.query == [URLQueryItem(name: "from", value: "JPY"), URLQueryItem(name: "to", value: "EUR")])
    }
}
