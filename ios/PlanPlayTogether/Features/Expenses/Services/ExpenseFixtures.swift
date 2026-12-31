import Foundation

/// A sample plan's money for previews and tests (EUR plan in Lisbon; Anna is "me", Ben and Maya are friends).
enum ExpenseFixtures {
    static let anna = UserSummary(id: "0193a000-0000-7000-8000-00000000000a", handle: "anna", displayName: "Anna Berg")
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

    static let members: [PlanMember] = [
        PlanMember(user: anna, role: .owner, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_000_000), leftAt: nil),
        PlanMember(user: ben, role: .member, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_100_000), leftAt: nil),
        PlanMember(user: maya, role: .member, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_200_000), leftAt: nil),
    ]

    static func eur(_ minor: Int64) -> Money { Money(amountMinor: minor, currency: "EUR") }

    static let identityFx = FxSnapshot(rate: try! ExchangeRate(string: "1.00000000"), source: .none)

    /// €96.00 dinner paid by Anna, equally among all three (3200 each).
    static let dinner = ExpenseSummary(
        id: "e-dinner", title: "Dinner at Ramiro", paidBy: anna, amount: eur(9_600), original: eur(9_600),
        fx: identityFx, eventId: "ev-dinner", eventTitle: "Seafood dinner", participantCount: 3, myShare: eur(3_200),
        createdAt: Date(timeIntervalSince1970: 1_797_500_000), version: 0)

    /// ¥3000 ramen paid by Ben at 0.0062 (€18.60), shared by Ben and Maya only.
    static let ramen = ExpenseSummary(
        id: "e-ramen", title: "Ramen", paidBy: ben, amount: eur(1_860),
        original: Money(amountMinor: 3_000, currency: "JPY"),
        fx: FxSnapshot(rate: try! ExchangeRate(string: "0.00620000"), source: .manual),
        eventId: nil, eventTitle: nil, participantCount: 2, myShare: nil,
        createdAt: Date(timeIntervalSince1970: 1_797_400_000), version: 1)

    static let dinnerDetail = ExpenseDetail(
        summary: dinner, splitType: .equal,
        splits: [
            ExpenseSplit(user: anna, share: eur(3_200), sharesWeight: nil),
            ExpenseSplit(user: ben, share: eur(3_200), sharesWeight: nil),
            ExpenseSplit(user: maya, share: eur(3_200), sharesWeight: nil),
        ],
        createdBy: anna)

    static let ramenDetail = ExpenseDetail(
        summary: ramen, splitType: .exact,
        splits: [
            ExpenseSplit(user: ben, share: eur(930), sharesWeight: nil),
            ExpenseSplit(user: maya, share: eur(930), sharesWeight: nil),
        ],
        createdBy: ben)

    static let page = CursorPage(items: [dinner, ramen], nextCursor: nil)

    /// Ben owes me (and sent a payment that waits for my confirmation); I owe Maya.
    static let balances = Balances(
        currency: "EUR",
        me: MyBalance(
            net: eur(1_750), totalOwedToMe: eur(3_200), totalIOwe: eur(1_450),
            members: [
                MemberBalance(user: ben, net: eur(3_200), pendingSettlementId: "s-pending"),
                MemberBalance(user: maya, net: eur(-1_450), pendingSettlementId: nil),
            ]),
        groupPairs: [
            GroupPair(from: ben, to: anna, amount: eur(3_200)),
            GroupPair(from: anna, to: maya, amount: eur(1_450)),
            GroupPair(from: maya, to: ben, amount: eur(930)),
        ])

    /// Who paid what, matching `balances`: the dinner and the ramen, plus a €103.00 apartment Maya paid for her and
    /// me (5150 each; not on the sample page), and a €5.00 payment I made to Maya (confirmed).
    static let spending = PlanSpending(
        currency: "EUR", total: eur(21_760),
        members: [
            PersonSpending(
                user: anna, share: eur(8_350), paidForExpenses: eur(9_600), paymentsSent: eur(500),
                paymentsReceived: eur(0), paidSoFar: eur(10_100), stillToPay: eur(1_450), toGetBack: eur(3_200),
                owes: [SpendingDebt(person: maya, amount: eur(1_450))],
                owedBy: [SpendingDebt(person: ben, amount: eur(3_200))]),
            PersonSpending(
                user: ben, share: eur(4_130), paidForExpenses: eur(1_860), paymentsSent: eur(0),
                paymentsReceived: eur(0), paidSoFar: eur(1_860), stillToPay: eur(3_200), toGetBack: eur(930),
                owes: [SpendingDebt(person: anna, amount: eur(3_200))],
                owedBy: [SpendingDebt(person: maya, amount: eur(930))]),
            PersonSpending(
                user: maya, share: eur(9_280), paidForExpenses: eur(10_300), paymentsSent: eur(0),
                paymentsReceived: eur(500), paidSoFar: eur(9_800), stillToPay: eur(930), toGetBack: eur(1_450),
                owes: [SpendingDebt(person: ben, amount: eur(930))],
                owedBy: [SpendingDebt(person: anna, amount: eur(1_450))]),
        ])

    /// The sample data's one-person plan ("Sunday hike" in the plans' sample data): only Anna, so solo mode.
    static let soloPlanId = "p-hike"
    static let soloContext = PlanContext(
        planId: soloPlanId, title: "Sunday hike", currency: "EUR", startDate: CalendarDate("2026-12-20")!,
        endDate: CalendarDate("2026-12-20")!, days: [CalendarDate("2026-12-20")!], myRole: .owner)
    /// Me in the sample data (`PreviewCurrentUserProvider`'s id), so the form knows it is alone.
    static let soloMe = UserSummary(id: PreviewCurrentUserProvider().id, handle: "anna_s", displayName: "Anna Schmidt")
    static let soloMembers = [PlanMember(
        user: soloMe, role: .owner, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_000_000), leftAt: nil)]
    /// €24.00 snacks, paid by me for me (what the solo plan's sample data answers a save with).
    static let soloDetail = ExpenseDetail(
        summary: ExpenseSummary(
            id: "e-snacks", title: "Snacks", paidBy: soloMe, amount: eur(2_400), original: eur(2_400), fx: identityFx,
            eventId: nil, eventTitle: nil, participantCount: 1, myShare: eur(2_400),
            createdAt: Date(timeIntervalSince1970: 1_797_600_000), version: 0),
        splitType: .equal, splits: [ExpenseSplit(user: soloMe, share: eur(2_400), sharesWeight: nil)],
        receiptMediaId: nil, receiptUrl: nil, createdBy: soloMe)
    static let soloBalances = Balances(
        currency: "EUR",
        me: MyBalance(net: eur(0), totalOwedToMe: eur(0), totalIOwe: eur(0), members: []),
        groupPairs: [])
    static let soloSpending = PlanSpending(
        currency: "EUR", total: eur(0),
        members: [PersonSpending(
            user: soloMe, share: eur(0), paidForExpenses: eur(0), paymentsSent: eur(0), paymentsReceived: eur(0),
            paidSoFar: eur(0), stillToPay: eur(0), toGetBack: eur(0), owes: [], owedBy: [])])

    /// Someone who is square with everyone (for previews).
    static let settledPerson = PersonSpending(
        user: ben, share: eur(4_000), paidForExpenses: eur(2_500), paymentsSent: eur(1_500), paymentsReceived: eur(0),
        paidSoFar: eur(4_000), stillToPay: eur(0), toGetBack: eur(0), owes: [], owedBy: [])

    static let events = [
        ExpenseEventOption(id: "ev-dinner", title: "Seafood dinner", dayDate: CalendarDate(year: 2026, month: 12, day: 18)),
        ExpenseEventOption(id: "ev-tram", title: "Tram 28", dayDate: CalendarDate(year: 2026, month: 12, day: 19)),
    ]

    static let suggestion = SuggestedRate(
        from: "JPY", to: "EUR", rate: try! ExchangeRate(string: "0.00610000"), source: "ECB",
        asOf: Date(timeIntervalSince1970: 1_797_350_400))
}
