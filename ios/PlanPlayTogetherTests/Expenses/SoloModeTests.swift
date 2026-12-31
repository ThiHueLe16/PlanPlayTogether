import Foundation
import Testing
@testable import PlanPlayTogether

/// Alone in a plan, the expense screens show only what was spent: no balances, no "paid by" or split.
@MainActor
struct SoloModeTests {
    private func formViewModel(
        mode: ExpenseFormMode = .create(eventId: nil), members: [PlanMember], me: String? = ExpenseFixtures.soloMe.id
    ) -> ExpenseFormViewModel {
        ExpenseFormViewModel(
            mode: mode, context: ExpenseTestData.context(),
            services: ExpenseTestData.services(
                repository: MockExpensesRepository(onMembers: { () throws(APIError) in members }),
                me: me),
            locale: ExpenseTestData.en, onSaved: { _ in })
    }

    @Test func aNewExpenseAloneIsSolo() async {
        let viewModel = formViewModel(members: ExpenseFixtures.soloMembers)
        #expect(!viewModel.isSolo)

        await viewModel.start()

        #expect(viewModel.isSolo)
        #expect(viewModel.draft.paidBy == ExpenseFixtures.soloMe.id)
        #expect(viewModel.draft.participants == [ExpenseFixtures.soloMe.id])
    }

    @Test func withOthersInThePlanTheFormSplits() async {
        let others = ExpenseFixtures.soloMembers + ExpenseFixtures.members.dropFirst()
        let viewModel = formViewModel(members: Array(others))
        await viewModel.start()
        #expect(!viewModel.isSolo)
    }

    @Test func anExpenseWithAFormerMemberIsNotSolo() async {
        let former = UserSummary(id: "u-left", displayName: "Old friend", isFormerMember: true)
        let detail = ExpenseTestData.detail(paidBy: ExpenseFixtures.soloMe, splits: [
            ExpenseSplit(user: ExpenseFixtures.soloMe, share: ExpenseFixtures.eur(4_800), sharesWeight: nil),
            ExpenseSplit(user: former, share: ExpenseFixtures.eur(4_800), sharesWeight: nil),
        ])
        let viewModel = formViewModel(mode: .edit(detail), members: ExpenseFixtures.soloMembers + [PlanMember(
            user: former, role: .member, status: .left, joinedAt: .now, leftAt: .now)])

        await viewModel.start()

        #expect(!viewModel.isSolo)
    }

    @Test func anExactSplitKeepsItsSectionSoItsAmountsCanBeFixed() async {
        let detail = ExpenseDetail(
            summary: ExpenseFixtures.soloDetail.summary, splitType: .exact, splits: ExpenseFixtures.soloDetail.splits,
            receiptMediaId: nil, receiptUrl: nil, createdBy: ExpenseFixtures.soloMe)
        let viewModel = formViewModel(mode: .edit(detail), members: ExpenseFixtures.soloMembers)

        await viewModel.start()
        viewModel.draft.amountText = "30"

        #expect(!viewModel.isSolo)
    }

    @Test func withoutKnowingWhoIAmTheFormIsNotSolo() async {
        let viewModel = formViewModel(members: ExpenseFixtures.soloMembers, me: nil)
        await viewModel.start()
        #expect(!viewModel.isSolo)
    }

    @Test func theExpensesScreenAloneShowsNoBalances() async {
        let viewModel = ExpensesViewModel(
            context: ExpenseFixtures.soloContext,
            repository: MockExpensesRepository(onBalances: { () throws(APIError) in ExpenseFixtures.soloBalances }))
        #expect(!viewModel.isSolo)

        await viewModel.load()

        #expect(viewModel.isSolo)
    }

    @Test func theExpensesScreenWithOthersShowsBalances() async {
        let viewModel = ExpensesViewModel(context: ExpenseFixtures.context, repository: MockExpensesRepository())
        await viewModel.load()
        #expect(!viewModel.isSolo)
    }

    @Test func thePlanRowShowsABalanceOnlyWithOthersOrMoneyOpen() {
        #expect(!PlanFixtures.hike.showsBalance)
        let lonely = PlanFixtures.hike
        let withMoney = PlanSummary(
            id: lonely.id, title: lonely.title, destination: lonely.destination, startDate: lonely.startDate,
            endDate: lonely.endDate, currency: lonely.currency, coverUrl: nil, memberAvatars: lonely.memberAvatars,
            memberCount: 1, unread: .zero, myNetBalance: ExpenseFixtures.eur(-500))
        #expect(withMoney.showsBalance)
        let withFriend = PlanSummary(
            id: lonely.id, title: lonely.title, destination: lonely.destination, startDate: lonely.startDate,
            endDate: lonely.endDate, currency: lonely.currency, coverUrl: nil, memberAvatars: lonely.memberAvatars,
            memberCount: 2, unread: .zero, myNetBalance: .zero("EUR"))
        #expect(withFriend.showsBalance)
    }
}
