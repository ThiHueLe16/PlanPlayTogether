/// Where I stand with one person and why, and the plan's payments: sending, confirming, rejecting, cancelling.
protocol SettlementsRepository: Sendable {
    func pairwise(planId: String, userId: String) async throws(APIError) -> PairwiseBalance
    /// Newest first; `status` = only that status.
    func settlements(planId: String, status: SettlementStatus?, page: PageRequest) async throws(APIError) -> CursorPage<Settlement>
    func create(planId: String, _ body: CreateSettlementBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement
    func confirm(id: String, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement
    func reject(id: String, reason: String, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement
    func cancel(id: String) async throws(APIError) -> Settlement
}
