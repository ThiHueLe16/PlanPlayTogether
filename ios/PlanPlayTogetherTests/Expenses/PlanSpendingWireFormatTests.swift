import Foundation
import Testing
@testable import PlanPlayTogether

/// `GET /plans/{planId}/spending` as the contract writes it (§8, "Spending response").
struct PlanSpendingWireFormatTests {
    @Test func decodesTheContractShape() throws {
        let spending = try JSONCoding.decoder().decode(PlanSpending.self, from: Data("""
        {"currency": "EUR", "total": {"amountMinor": 1300, "currency": "EUR"},
         "members": [
          {"user": {"id": "u-a", "displayName": "Anna", "isFormerMember": false},
           "share": {"amountMinor": 500, "currency": "EUR"},
           "paidForExpenses": {"amountMinor": 900, "currency": "EUR"},
           "paymentsSent": {"amountMinor": 0, "currency": "EUR"},
           "paymentsReceived": {"amountMinor": 100, "currency": "EUR"},
           "paidSoFar": {"amountMinor": 800, "currency": "EUR"},
           "stillToPay": {"amountMinor": 0, "currency": "EUR"},
           "toGetBack": {"amountMinor": 300, "currency": "EUR"},
           "owes": [],
           "owedBy": [{"person": {"id": "u-b", "isFormerMember": false}, "amount": {"amountMinor": 100, "currency": "EUR"}},
                      {"person": {"id": "u-c", "isFormerMember": true}, "amount": {"amountMinor": 200, "currency": "EUR"}}]}
         ]}
        """.utf8))

        #expect(spending.total == Money(amountMinor: 1_300, currency: "EUR"))
        let anna = try #require(spending.members.first)
        #expect(anna.share.amountMinor == 500)
        #expect(anna.paidSoFar.amountMinor == 800)
        #expect(anna.paymentsReceived.amountMinor == 100)
        #expect(anna.owes.isEmpty)
        #expect(anna.owedBy.map(\.person.id) == ["u-b", "u-c"])
        #expect(anna.owedBy[1].person.isFormerMember)
        #expect(!anna.isSettled)
    }

    @Test func theEndpointIsThePlansSpending() {
        #expect(ExpenseEndpoints.spending(planId: "p-1").path == "/plans/p-1/spending")
    }
}
