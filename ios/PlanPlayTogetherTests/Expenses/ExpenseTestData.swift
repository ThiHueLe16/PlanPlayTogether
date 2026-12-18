import Foundation
@testable import PlanPlayTogether

/// Helpers for the expense tests.
enum ExpenseTestData {
    static let en = Locale(identifier: "en_US")
    static let de = Locale(identifier: "de_DE")
    static var anna: String { ExpenseFixtures.anna.id }
    static var ben: String { ExpenseFixtures.ben.id }
    static var maya: String { ExpenseFixtures.maya.id }

    static func context(myRole: PlanRole = .owner) -> PlanContext {
        let base = ExpenseFixtures.context
        return PlanContext(
            planId: base.planId, title: base.title, currency: base.currency, startDate: base.startDate,
            endDate: base.endDate, days: base.days, myRole: myRole)
    }

    static func services(
        repository: MockExpensesRepository = MockExpensesRepository(), me: String? = ExpenseFixtures.anna.id,
        uploader: MockMediaUploader = MockMediaUploader(), realtime: FakeRealtimeClient = FakeRealtimeClient()
    ) -> ExpenseServices {
        ExpenseServices(repository: repository, realtime: realtime, currentUser: MockCurrentUser(id: me), uploader: uploader)
    }

    /// A draft for the EUR plan: "Taxi" €30.00 paid by Anna, shared by all three.
    static func draft() -> ExpenseDraft {
        var draft = ExpenseDraft(planCurrency: "EUR", me: anna, members: [anna, ben, maya])
        draft.title = "Taxi"
        draft.amountText = "30"
        return draft
    }

    static func detail(
        _ base: ExpenseDetail = ExpenseFixtures.dinnerDetail, title: String? = nil, version: Int? = nil,
        paidBy: UserSummary? = nil, splits: [ExpenseSplit]? = nil, createdBy: UserSummary? = nil
    ) -> ExpenseDetail {
        let s = base.summary
        let summary = ExpenseSummary(
            id: s.id, title: title ?? s.title, paidBy: paidBy ?? s.paidBy, amount: s.amount, original: s.original,
            fx: s.fx, eventId: s.eventId, eventTitle: s.eventTitle, participantCount: s.participantCount,
            myShare: s.myShare, createdAt: s.createdAt, version: version ?? s.version)
        return ExpenseDetail(
            summary: summary, splitType: base.splitType, splits: splits ?? base.splits,
            receiptMediaId: base.receiptMediaId, receiptUrl: base.receiptUrl, createdBy: createdBy ?? base.createdBy)
    }
}
