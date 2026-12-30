import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct ExpenseDetailViewModelTests {
    private final class Changes {
        var count = 0
    }

    private func makeViewModel(
        repository: MockExpensesRepository = MockExpensesRepository(), me: String? = ExpenseTestData.anna,
        role: PlanRole = .owner, changes: Changes = Changes()
    ) -> ExpenseDetailViewModel {
        ExpenseDetailViewModel(
            expenseId: ExpenseFixtures.dinner.id, context: ExpenseTestData.context(myRole: role),
            repository: repository, currentUser: MockCurrentUser(id: me), onChanged: { changes.count += 1 })
    }

    @Test func loadsTheExpenseAndMyPart() async {
        let viewModel = makeViewModel()

        await viewModel.load()

        #expect(viewModel.detail.value == ExpenseFixtures.dinnerDetail)
        #expect(viewModel.myShare == ExpenseFixtures.eur(3_200))
    }

    @Test func theCreatorThePayerOrTheOwnerMayChangeIt() async {
        // Created by Ben, paid by Maya.
        let expense = ExpenseTestData.detail(paidBy: ExpenseFixtures.maya, createdBy: ExpenseFixtures.ben)
        let repository = MockExpensesRepository(onExpense: { _ throws(APIError) in expense })

        for (me, role, allowed) in [
            (ExpenseTestData.anna, PlanRole.owner, true), (ExpenseTestData.ben, .member, true),
            (ExpenseTestData.maya, .member, true), (ExpenseTestData.anna, .member, false),
        ] {
            let viewModel = makeViewModel(repository: repository, me: me, role: role)
            await viewModel.load()
            #expect(viewModel.canChange == allowed)
        }
    }

    @Test func deletingClosesTheScreen() async {
        let repository = MockExpensesRepository()
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()

        await viewModel.delete()

        #expect(viewModel.isDeleted)
        #expect(repository.calls.deleted == ["e-dinner"])
    }

    @Test func anExpenseAlreadyGoneCountsAsDeleted() async {
        let viewModel = makeViewModel(repository: MockExpensesRepository(
            onDelete: { _ throws(APIError) in throw ServerErrors.make(.expenseNotFound, status: 404) }))

        await viewModel.delete()

        #expect(viewModel.isDeleted)
    }

    @Test func anExpenseWithAFormerMemberCantBeDeleted() async {
        let viewModel = makeViewModel(repository: MockExpensesRepository(
            onDelete: { _ throws(APIError) in throw ServerErrors.make(.expenseHasFormerMember, status: 409) }))

        await viewModel.delete()

        #expect(!viewModel.isDeleted)
        #expect(viewModel.problem?.contains("left the plan") == true)
    }

    @Test func openedFromAnOldLinkADeletedExpenseSaysSo() async {
        let viewModel = ExpenseDetailViewModel(
            expenseId: "e-gone", context: ExpenseFixtures.context,
            repository: MockExpensesRepository(onExpense: { _ throws(APIError) in
                throw ServerErrors.make(.expenseNotFound, status: 404)
            }),
            currentUser: MockCurrentUser(id: ExpenseFixtures.anna.id), closesWhenGone: false)

        await viewModel.load()

        #expect(!viewModel.isGone)
        guard case .failed(let problem) = viewModel.detail else {
            Issue.record("Expected the deleted state")
            return
        }
        #expect(problem.message == "This expense was deleted.")
        #expect(!problem.canRetry)
    }

    @Test func deletedBySomeoneElseCloses() async {
        let changes = Changes()
        let viewModel = makeViewModel(
            repository: MockExpensesRepository(onExpense: { _ throws(APIError) in
                throw ServerErrors.make(.expenseNotFound, status: 404)
            }),
            changes: changes)

        await viewModel.load()

        #expect(viewModel.isGone)
        #expect(changes.count == 1)
    }

    @Test func aSavedEditIsShownAndTheListTold() async {
        let changes = Changes()
        let viewModel = makeViewModel(changes: changes)
        await viewModel.load()

        viewModel.apply(ExpenseTestData.detail(title: "Dinner + tip", version: 1))

        #expect(viewModel.detail.value?.summary.title == "Dinner + tip")
        #expect(changes.count == 1)
    }
}
