/// A plan's expenses and balances, and what the expense form needs (members, events, rates).
protocol ExpensesRepository: Sendable {
    /// Newest first; `eventId` = only that event's expenses.
    func expenses(planId: String, eventId: String?, page: PageRequest) async throws(APIError) -> CursorPage<ExpenseSummary>
    func expense(id: String) async throws(APIError) -> ExpenseDetail
    func createExpense(planId: String, _ body: ExpenseBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> ExpenseDetail
    func updateExpense(id: String, _ body: ExpenseBody) async throws(APIError) -> ExpenseDetail
    func deleteExpense(id: String) async throws(APIError)
    func balances(planId: String) async throws(APIError) -> Balances
    /// The plan's total and who paid what.
    func spending(planId: String) async throws(APIError) -> PlanSpending
    func members(planId: String) async throws(APIError) -> [PlanMember]
    func eventOptions(planId: String) async throws(APIError) -> [ExpenseEventOption]
    /// `nil` when the provider has no rate for the pair.
    func suggestedRate(from: String, to: String) async throws(APIError) -> SuggestedRate?
}
