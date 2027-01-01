import Foundation

/// Sample data for previews.
enum PlanFixtures {
    static let anna = UserSummary(id: "u-anna", handle: "anna_s", displayName: "Anna Schmidt")
    static let ben = UserSummary(id: "u-ben", handle: "ben", displayName: "Ben Okafor")
    static let maya = UserSummary(id: "u-maya", handle: "maya", displayName: "Maya Lindqvist")
    static let newcomer = UserSummary(id: "u-new")

    static let lisbon = PlanSummary(
        id: "p-lisbon", title: "Lisbon long weekend", destination: "Lisbon, Portugal",
        startDate: CalendarDate("2026-12-12")!, endDate: CalendarDate("2026-12-14")!, currency: "EUR", coverUrl: nil,
        memberAvatars: [anna, ben, maya, newcomer], memberCount: 5,
        unread: PlanUnread(chat: 3, itinerary: 2, expenses: 1), myNetBalance: Money(amountMinor: 2_250, currency: "EUR"))

    static let tokyo = PlanSummary(
        id: "p-tokyo", title: "Tokyo", destination: nil,
        startDate: CalendarDate("2027-04-01")!, endDate: CalendarDate("2027-04-10")!, currency: "JPY", coverUrl: nil,
        memberAvatars: [anna, ben], memberCount: 2, unread: PlanUnread(chat: 100, itinerary: 20, expenses: 0),
        myNetBalance: Money(amountMinor: -4_800, currency: "JPY"))

    static let hike = PlanSummary(
        id: "p-hike", title: "Sunday hike", destination: "Tegernsee",
        startDate: CalendarDate("2026-12-20")!, endDate: CalendarDate("2026-12-20")!, currency: "EUR", coverUrl: nil,
        memberAvatars: [anna], memberCount: 1, unread: .zero, myNetBalance: .zero("EUR"))

    /// Only Anna: the sample data's plan for solo mode (its expenses in `ExpenseFixtures.soloPlanId`).
    static let hikeDetail = PlanDetail(
        id: hike.id, title: hike.title, destination: hike.destination, description: nil,
        startDate: hike.startDate, endDate: hike.endDate, currency: "EUR", coverUrl: nil,
        memberAvatars: hike.memberAvatars, memberCount: 1, unread: .zero, myNetBalance: .zero("EUR"),
        days: [hike.startDate], myRole: .owner, createdBy: anna, version: 1)

    static let lisbonDetail = PlanDetail(
        id: lisbon.id, title: lisbon.title, destination: lisbon.destination,
        description: "Pastéis, trams and a day in Sintra.", startDate: lisbon.startDate, endDate: lisbon.endDate,
        currency: "EUR", coverUrl: nil, memberAvatars: lisbon.memberAvatars, memberCount: 5, unread: lisbon.unread,
        myNetBalance: lisbon.myNetBalance,
        days: [CalendarDate("2026-12-12")!, CalendarDate("2026-12-13")!, CalendarDate("2026-12-14")!],
        myRole: .owner, createdBy: anna, version: 3)

    /// A guest (no account yet) Anna added, for previews.
    static let guest = PlanMember(
        user: UserSummary(id: "g-carla", displayName: "Carla", isGuest: true), role: .member, status: .active,
        joinedAt: Date(timeIntervalSince1970: 1_790_300_000), leftAt: nil, addedBy: anna.id)

    /// The hike's only member.
    static let hikeMembers = [PlanMember(
        user: anna, role: .owner, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_000_000), leftAt: nil)]

    static let members: [PlanMember] = [
        PlanMember(user: anna, role: .owner, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_000_000), leftAt: nil),
        PlanMember(user: ben, role: .member, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_100_000), leftAt: nil),
        PlanMember(user: maya, role: .member, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_200_000), leftAt: nil),
        PlanMember(user: newcomer, role: .member, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_300_000), leftAt: nil),
    ]

    static let invites: [InviteSummary] = [
        InviteSummary(inviteId: "i-1", joinCode: "K7Q2M9XD", expiresAt: Date().addingTimeInterval(72 * 3600),
                      useCount: 1, maxUses: nil),
        InviteSummary(inviteId: "i-2", joinCode: "P4ZW8NRT", expiresAt: Date().addingTimeInterval(20 * 3600),
                      useCount: 2, maxUses: 5),
    ]

    static let invitePreview = InvitePreview(
        planId: lisbon.id, planTitle: lisbon.title, destination: lisbon.destination, startDate: lisbon.startDate,
        endDate: lisbon.endDate, coverUrl: nil, inviter: anna, memberCount: 5, alreadyMember: false)

    static let deletionPreview = DeletionPreview(
        eventCount: 7, photoCount: 12, expenseCount: 9, messageCount: 214,
        openBalances: [
            OpenBalance(from: ben, to: anna, amount: Money(amountMinor: 2_250, currency: "EUR")),
            OpenBalance(from: maya, to: anna, amount: Money(amountMinor: 1_480, currency: "EUR")),
        ])

    static let deletedPlans: [DeletedPlan] = [
        DeletedPlan(id: "p-old", title: "Ski trip", deletedAt: Date().addingTimeInterval(-2 * 86_400),
                    purgeAfter: Date().addingTimeInterval(28 * 86_400)),
        DeletedPlan(id: "p-older", title: "Birthday dinner", deletedAt: Date().addingTimeInterval(-25 * 86_400),
                    purgeAfter: Date().addingTimeInterval(5 * 86_400)),
    ]

    static let balanceBlocks: [MemberBalanceBlock] = [
        MemberBalanceBlock(with: ben, net: Money(amountMinor: 2_250, currency: "EUR"), pendingSettlementId: nil),
        MemberBalanceBlock(with: maya, net: .zero("EUR"), pendingSettlementId: "s-1"),
    ]
}
