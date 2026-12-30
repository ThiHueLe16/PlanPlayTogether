struct LiveSettlementsRepository: SettlementsRepository {
    let api: APIClient

    func pairwise(planId: String, userId: String) async throws(APIError) -> PairwiseBalance {
        try await api.send(SettlementEndpoints.pairwise(planId: planId, userId: userId))
    }

    func settlements(planId: String, status: SettlementStatus?, page: PageRequest) async throws(APIError) -> CursorPage<Settlement> {
        try await api.send(SettlementEndpoints.settlements(planId: planId, status: status, page: page))
    }

    func create(planId: String, _ body: CreateSettlementBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement {
        try await api.send(SettlementEndpoints.create(planId: planId, body, idempotencyKey: idempotencyKey))
    }

    func confirm(id: String, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement {
        try await api.send(SettlementEndpoints.confirm(id: id, idempotencyKey: idempotencyKey))
    }

    func reject(id: String, reason: String, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement {
        try await api.send(SettlementEndpoints.reject(
            id: id, RejectSettlementBody(reason: reason), idempotencyKey: idempotencyKey))
    }

    func cancel(id: String) async throws(APIError) -> Settlement {
        try await api.send(SettlementEndpoints.cancel(id: id))
    }
}
