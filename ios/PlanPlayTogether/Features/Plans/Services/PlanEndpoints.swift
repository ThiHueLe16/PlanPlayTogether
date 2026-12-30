import Foundation

/// The plan calls of this feature (contract §6).
enum PlanEndpoints {
    static func plans(_ page: PageRequest) -> Endpoint<CursorPage<PlanSummary>> {
        Endpoint(.get, "/plans", query: page.queryItems)
    }

    /// Ordered and filtered by date; a `nextCursor` must go back with the same `order`.
    static func plans(_ page: PageRequest, order: PlanListOrder) -> Endpoint<CursorPage<PlanSummary>> {
        Endpoint(.get, "/plans", query: page.queryItems + order.queryItems)
    }

    /// (idem): one key per create form, reused for every retry.
    static func create(_ body: CreatePlanBody, idempotencyKey: IdempotencyKey) -> Endpoint<PlanDetail> {
        Endpoint(.post, "/plans", body: body, idempotencyKey: idempotencyKey)
    }

    static func detail(planId: String) -> Endpoint<PlanDetail> {
        Endpoint(.get, "/plans/\(planId)")
    }

    /// I opened the section: its `unread` count clears.
    static func markSeen(planId: String, section: PlanSeenSection) -> Endpoint<EmptyResponse> {
        Endpoint(.put, "/plans/\(planId)/seen/\(section.rawValue)")
    }

    static func members(planId: String) -> Endpoint<[PlanMember]> {
        PlanScopeEndpoints.members(planId: planId)
    }
}
