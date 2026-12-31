import os

/// For previews and sample data: fixed plans, instant answers. Remembers which sections were opened, so their badges
/// stay cleared like on the server.
final class PreviewPlansRepository: PlansRepository {
    private let plans: [PlanSummary]
    private let seen = OSAllocatedUnfairLock(initialState: Set<PlanSeenSection>())

    init(plans: [PlanSummary] = [PlanFixtures.lisbon, PlanFixtures.tokyo, PlanFixtures.hike]) {
        self.plans = plans
    }

    func plans(_ page: PageRequest) async throws(APIError) -> CursorPage<PlanSummary> {
        CursorPage(items: plans, nextCursor: nil)
    }

    /// Sample data has one page: ordered and filtered here with the server's rules.
    func plans(_ page: PageRequest, order: PlanListOrder) async throws(APIError) -> CursorPage<PlanSummary> {
        CursorPage(items: plans.filter(order.includes).sorted(by: order.isOrdered), nextCursor: nil)
    }

    func createPlan(_ body: CreatePlanBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> PlanDetail {
        PlanFixtures.lisbonDetail
    }

    func plan(id: String) async throws(APIError) -> PlanDetail {
        if id == PlanFixtures.hikeDetail.id { return PlanFixtures.hikeDetail }
        let plan = PlanFixtures.lisbonDetail
        var unread = plan.unread
        for section in seen.withLock({ $0 }) {
            unread = unread.clearing(section == .itinerary ? .itinerary : .expenses)
        }
        return plan.with(unread: unread)
    }

    func markSeen(planId: String, section: PlanSeenSection) async throws(APIError) {
        _ = seen.withLock { $0.insert(section) }
    }

    func members(planId: String) async throws(APIError) -> [PlanMember] {
        planId == PlanFixtures.hikeDetail.id ? PlanFixtures.hikeMembers : PlanFixtures.members
    }
}
