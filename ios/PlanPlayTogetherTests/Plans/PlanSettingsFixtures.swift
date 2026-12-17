import Foundation
@testable import PlanPlayTogether

/// Plans and errors for the plan-settings tests.
enum PlanSettingsFixtures {
    /// `PlanFixtures.lisbonDetail` with some fields changed.
    static func plan(
        title: String = PlanFixtures.lisbonDetail.title,
        destination: String? = PlanFixtures.lisbonDetail.destination,
        description: String? = PlanFixtures.lisbonDetail.description,
        endDate: CalendarDate = PlanFixtures.lisbonDetail.endDate,
        coverUrl: URL? = nil,
        memberCount: Int = 5,
        myRole: PlanRole = .owner,
        version: Int = 3
    ) -> PlanDetail {
        let base = PlanFixtures.lisbonDetail
        return PlanDetail(
            id: base.id, title: title, destination: destination, description: description,
            startDate: base.startDate, endDate: endDate, currency: base.currency, coverUrl: coverUrl,
            memberAvatars: base.memberAvatars, memberCount: memberCount, unreadCount: base.unreadCount,
            myNetBalance: base.myNetBalance, days: base.days, myRole: myRole, createdBy: base.createdBy,
            version: version)
    }

    /// `409 MEMBER_HAS_OPEN_BALANCE` as the server sends it: one open balance with Ben, one pending payment with Maya.
    static let openBalance = ServerErrors.make(.memberHasOpenBalance, status: 409, details: .object([
        "balances": .array([
            .object([
                "with": .object(["id": .string("u-ben"), "displayName": .string("Ben Okafor"), "isFormerMember": .bool(false)]),
                "net": .object(["amountMinor": .number(-2250), "currency": .string("EUR")]),
            ]),
            .object([
                "with": .object(["id": .string("u-maya"), "isFormerMember": .bool(false)]),
                "net": .object(["amountMinor": .number(0), "currency": .string("EUR")]),
                "pendingSettlementId": .string("s-1"),
            ]),
        ]),
    ]))
}
