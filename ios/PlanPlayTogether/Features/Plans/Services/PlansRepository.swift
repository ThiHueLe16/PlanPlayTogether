/// The signed-in user's plans.
protocol PlansRepository: Sendable {
    /// My ACTIVE plans, newest joined first.
    func plans(_ page: PageRequest) async throws(APIError) -> CursorPage<PlanSummary>

    func createPlan(_ body: CreatePlanBody) async throws(APIError) -> PlanDetail

    func plan(id: String) async throws(APIError) -> PlanDetail

    /// The plan's ACTIVE members.
    func members(planId: String) async throws(APIError) -> [PlanMember]
}
