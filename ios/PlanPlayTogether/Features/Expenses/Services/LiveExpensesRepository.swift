struct LiveExpensesRepository: ExpensesRepository {
    let api: APIClient

    func expenses(planId: String, eventId: String?, page: PageRequest) async throws(APIError) -> CursorPage<ExpenseSummary> {
        try await api.send(ExpenseEndpoints.expenses(planId: planId, eventId: eventId, page: page))
    }

    func expense(id: String) async throws(APIError) -> ExpenseDetail {
        try await api.send(ExpenseEndpoints.expense(id: id))
    }

    func createExpense(planId: String, _ body: ExpenseBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> ExpenseDetail {
        try await api.send(ExpenseEndpoints.create(planId: planId, body, idempotencyKey: idempotencyKey))
    }

    func updateExpense(id: String, _ body: ExpenseBody) async throws(APIError) -> ExpenseDetail {
        try await api.send(ExpenseEndpoints.update(id: id, body))
    }

    func deleteExpense(id: String) async throws(APIError) {
        _ = try await api.send(ExpenseEndpoints.delete(id: id))
    }

    func balances(planId: String) async throws(APIError) -> Balances {
        try await api.send(ExpenseEndpoints.balances(planId: planId))
    }

    func spending(planId: String) async throws(APIError) -> PlanSpending {
        try await api.send(ExpenseEndpoints.spending(planId: planId))
    }

    func members(planId: String) async throws(APIError) -> [PlanMember] {
        try await api.send(PlanScopeEndpoints.members(planId: planId))
    }

    func eventOptions(planId: String) async throws(APIError) -> [ExpenseEventOption] {
        try await api.send(ExpenseEndpoints.eventOptions(planId: planId)).events
    }

    func suggestedRate(from: String, to: String) async throws(APIError) -> SuggestedRate? {
        try await api.send(ExpenseEndpoints.suggestedRate(from: from, to: to))
    }
}
