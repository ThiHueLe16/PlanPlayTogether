/// For previews: fixed plans, instant answers.
struct PreviewPlansRepository: PlansRepository {
    var plans: [PlanSummary] = [PlanFixtures.lisbon, PlanFixtures.tokyo, PlanFixtures.hike]

    func plans(_ page: PageRequest) async throws(APIError) -> CursorPage<PlanSummary> {
        CursorPage(items: plans, nextCursor: nil)
    }

    func createPlan(_ body: CreatePlanBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> PlanDetail {
        PlanFixtures.lisbonDetail
    }

    func plan(id: String) async throws(APIError) -> PlanDetail {
        PlanFixtures.lisbonDetail
    }

    func members(planId: String) async throws(APIError) -> [PlanMember] {
        PlanFixtures.members
    }
}
