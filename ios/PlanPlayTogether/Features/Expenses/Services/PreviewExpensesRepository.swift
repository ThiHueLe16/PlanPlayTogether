/// For SwiftUI previews: the fixture plan's money; saving answers at once.
struct PreviewExpensesRepository: ExpensesRepository {
    var page = ExpenseFixtures.page

    func expenses(planId: String, eventId: String?, page request: PageRequest) async throws(APIError) -> CursorPage<ExpenseSummary> {
        page
    }

    func expense(id: String) async throws(APIError) -> ExpenseDetail {
        id == ExpenseFixtures.ramen.id ? ExpenseFixtures.ramenDetail : ExpenseFixtures.dinnerDetail
    }

    func createExpense(planId: String, _ body: ExpenseBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> ExpenseDetail {
        ExpenseFixtures.dinnerDetail
    }

    func updateExpense(id: String, _ body: ExpenseBody) async throws(APIError) -> ExpenseDetail {
        ExpenseFixtures.dinnerDetail
    }

    func deleteExpense(id: String) async throws(APIError) {}

    func balances(planId: String) async throws(APIError) -> Balances { ExpenseFixtures.balances }

    func spending(planId: String) async throws(APIError) -> PlanSpending { ExpenseFixtures.spending }

    func members(planId: String) async throws(APIError) -> [PlanMember] { ExpenseFixtures.members }

    func eventOptions(planId: String) async throws(APIError) -> [ExpenseEventOption] { ExpenseFixtures.events }

    func suggestedRate(from: String, to: String) async throws(APIError) -> SuggestedRate? { ExpenseFixtures.suggestion }
}
