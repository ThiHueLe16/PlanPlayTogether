import Foundation

/// The expense, balance and rate calls (contract §8).
enum ExpenseEndpoints {
    static func expenses(planId: String, eventId: String?, page: PageRequest) -> Endpoint<CursorPage<ExpenseSummary>> {
        var query = page.queryItems
        if let eventId { query.append(URLQueryItem(name: "eventId", value: eventId)) }
        return Endpoint(.get, "/plans/\(planId)/expenses", query: query)
    }

    static func expense(id: String) -> Endpoint<ExpenseDetail> {
        Endpoint(.get, "/expenses/\(id)")
    }

    /// One key per "add expense" form, so a retry after a lost answer gets the same expense.
    static func create(planId: String, _ body: ExpenseBody, idempotencyKey: IdempotencyKey) -> Endpoint<ExpenseDetail> {
        Endpoint(.post, "/plans/\(planId)/expenses", body: body, idempotencyKey: idempotencyKey)
    }

    static func update(id: String, _ body: ExpenseBody) -> Endpoint<ExpenseDetail> {
        Endpoint(.patch, "/expenses/\(id)", body: body)
    }

    static func delete(id: String) -> Endpoint<EmptyResponse> {
        Endpoint(.delete, "/expenses/\(id)")
    }

    static func balances(planId: String) -> Endpoint<Balances> {
        Endpoint(.get, "/plans/\(planId)/balances")
    }

    static func spending(planId: String) -> Endpoint<PlanSpending> {
        Endpoint(.get, "/plans/\(planId)/spending")
    }

    /// `nil` (204) when the provider has no rate for the pair.
    static func suggestedRate(from: String, to: String) -> Endpoint<SuggestedRate?> {
        Endpoint(.get, "/fx/suggested-rate", query: [URLQueryItem(name: "from", value: from), URLQueryItem(name: "to", value: to)])
    }

    static func eventOptions(planId: String) -> Endpoint<ExpenseEventOptions> {
        Endpoint(.get, "/plans/\(planId)/itinerary")
    }
}
