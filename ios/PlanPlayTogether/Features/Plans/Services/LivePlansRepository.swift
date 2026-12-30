struct LivePlansRepository: PlansRepository {
    let api: APIClient

    func plans(_ page: PageRequest) async throws(APIError) -> CursorPage<PlanSummary> {
        try await api.send(PlanEndpoints.plans(page))
    }

    func plans(_ page: PageRequest, order: PlanListOrder) async throws(APIError) -> CursorPage<PlanSummary> {
        try await api.send(PlanEndpoints.plans(page, order: order))
    }

    func createPlan(_ body: CreatePlanBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> PlanDetail {
        try await api.send(PlanEndpoints.create(body, idempotencyKey: idempotencyKey))
    }

    func plan(id: String) async throws(APIError) -> PlanDetail {
        try await api.send(PlanEndpoints.detail(planId: id))
    }

    func markSeen(planId: String, section: PlanSeenSection) async throws(APIError) {
        _ = try await api.send(PlanEndpoints.markSeen(planId: planId, section: section))
    }

    func members(planId: String) async throws(APIError) -> [PlanMember] {
        try await api.send(PlanEndpoints.members(planId: planId))
    }
}
