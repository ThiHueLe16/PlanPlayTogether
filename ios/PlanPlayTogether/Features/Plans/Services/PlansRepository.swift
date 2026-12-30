/// The signed-in user's plans.
protocol PlansRepository: Sendable {
    /// My ACTIVE plans, newest joined first.
    func plans(_ page: PageRequest) async throws(APIError) -> CursorPage<PlanSummary>

    /// My ACTIVE plans ordered and filtered by date (contract §6, "Plan list order").
    func plans(_ page: PageRequest, order: PlanListOrder) async throws(APIError) -> CursorPage<PlanSummary>

    /// Retried with the same `idempotencyKey`, a create whose answer was lost returns the same plan.
    func createPlan(_ body: CreatePlanBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> PlanDetail

    func plan(id: String) async throws(APIError) -> PlanDetail

    /// Clears the section's unread count (I opened it).
    func markSeen(planId: String, section: PlanSeenSection) async throws(APIError)

    /// The plan's ACTIVE members.
    func members(planId: String) async throws(APIError) -> [PlanMember]
}
