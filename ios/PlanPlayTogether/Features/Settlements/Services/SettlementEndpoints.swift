import Foundation

/// The pairwise balance and payment calls (contract §8).
enum SettlementEndpoints {
    static func pairwise(planId: String, userId: String) -> Endpoint<PairwiseBalance> {
        Endpoint(.get, "/plans/\(planId)/balances/with/\(userId)")
    }

    /// Newest first; `status` = only that status.
    static func settlements(
        planId: String, status: SettlementStatus?, page: PageRequest
    ) -> Endpoint<CursorPage<Settlement>> {
        var query = page.queryItems
        if let status { query.append(URLQueryItem(name: "status", value: status.rawValue)) }
        return Endpoint(.get, "/plans/\(planId)/settlements", query: query)
    }

    /// One key per "settle up" sheet, so a retry after a lost answer gets the same payment.
    static func create(
        planId: String, _ body: CreateSettlementBody, idempotencyKey: IdempotencyKey
    ) -> Endpoint<Settlement> {
        Endpoint(.post, "/plans/\(planId)/settlements", body: body, idempotencyKey: idempotencyKey)
    }

    static func confirm(id: String, idempotencyKey: IdempotencyKey) -> Endpoint<Settlement> {
        Endpoint(.post, "/settlements/\(id)/confirm", idempotencyKey: idempotencyKey)
    }

    static func reject(id: String, _ body: RejectSettlementBody, idempotencyKey: IdempotencyKey) -> Endpoint<Settlement> {
        Endpoint(.post, "/settlements/\(id)/reject", body: body, idempotencyKey: idempotencyKey)
    }

    static func cancel(id: String) -> Endpoint<Settlement> {
        Endpoint(.post, "/settlements/\(id)/cancel")
    }
}
