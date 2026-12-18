import Foundation

/// A sample plan's payments for previews, sample data and tests (EUR plan in Lisbon). Anna is "me" (the id the
/// preview user provider answers with); Ben owes me €32.00 and sent €20.00 that waits for my confirmation; I owe
/// Maya €14.50 and already paid her €5.00.
enum SettlementFixtures {
    static let anna = UserSummary(id: "u-anna", handle: "anna", displayName: "Anna Berg")
    static let ben = UserSummary(id: "0193a000-0000-7000-8000-00000000000b", handle: "ben", displayName: "Ben Okafor")
    static let maya = UserSummary(id: "0193a000-0000-7000-8000-00000000000c", handle: "maya", displayName: "Maya Lindqvist")

    static let context = PlanContext(
        planId: "0193a000-0000-7000-8000-000000000001", title: "Lisbon long weekend", currency: "EUR",
        startDate: CalendarDate(year: 2026, month: 12, day: 18)!, endDate: CalendarDate(year: 2026, month: 12, day: 20)!,
        days: [
            CalendarDate(year: 2026, month: 12, day: 18)!, CalendarDate(year: 2026, month: 12, day: 19)!,
            CalendarDate(year: 2026, month: 12, day: 20)!,
        ],
        myRole: .owner)

    static func eur(_ minor: Int64) -> Money { Money(amountMinor: minor, currency: "EUR") }

    private static func time(_ offset: TimeInterval) -> Date {
        Date(timeIntervalSince1970: 1_797_500_000 + offset)
    }

    static let proofUrl = URL(string: "https://example.com/proof.jpg")!

    /// Ben paid me €20.00; I haven't confirmed it yet.
    static let pendingFromBen = Settlement(
        id: "s-pending", from: ben, to: anna, amount: eur(2_000), proofUrl: proofUrl, note: "Half the dinner, rest tomorrow",
        status: .pendingConfirmation, createdAt: time(7_200), version: 0)

    /// I paid Maya €5.00 and she confirmed it.
    static let confirmedToMaya = Settlement(
        id: "s-confirmed", from: anna, to: maya, amount: eur(500), proofUrl: proofUrl, note: "Coffee",
        status: .confirmed, createdAt: time(3_600), decidedAt: time(3_900), version: 1)

    /// Ben's earlier try, which I rejected.
    static let rejectedFromBen = Settlement(
        id: "s-rejected", from: ben, to: anna, amount: eur(3_200), proofUrl: proofUrl,
        status: .rejected, rejectReason: "Nothing arrived on my account", createdAt: time(0), decidedAt: time(600),
        version: 1)

    static let page = CursorPage(items: [pendingFromBen, confirmedToMaya, rejectedFromBen], nextCursor: nil)

    /// Ben owes me €32.00: his share of the dinner I paid.
    static let withBen = PairwiseBalance(
        with: ben, net: eur(3_200),
        items: [
            PairwiseItem(type: .expense, id: "e-dinner", title: "Dinner at Ramiro", date: time(-3_600), effect: eur(3_200)),
        ])

    /// I owe Maya €14.50: €19.50 for the tram tickets she paid, less the €5.00 I already paid her.
    static let withMaya = PairwiseBalance(
        with: maya, net: eur(-1_450),
        items: [
            PairwiseItem(type: .settlement, id: "s-confirmed", title: "Coffee", date: time(3_900), effect: eur(500)),
            PairwiseItem(type: .expense, id: "e-tram", title: "Tram tickets", date: time(-7_200), effect: eur(-1_950)),
        ])
}
