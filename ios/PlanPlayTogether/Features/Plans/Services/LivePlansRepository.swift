struct LivePlansRepository: PlansRepository {
    let api: APIClient

    func plans(_ page: PageRequest) async throws(APIError) -> CursorPage<PlanSummary> {
        try await api.send(PlanEndpoints.plans(page))
    }

    func createPlan(_ body: CreatePlanBody) async throws(APIError) -> PlanDetail {
        try await api.send(PlanEndpoints.create(body))
    }

    func plan(id: String) async throws(APIError) -> PlanDetail {
        try await api.send(PlanEndpoints.detail(planId: id))
    }

    func members(planId: String) async throws(APIError) -> [PlanMember] {
        try await api.send(PlanEndpoints.members(planId: planId))
    }
}
