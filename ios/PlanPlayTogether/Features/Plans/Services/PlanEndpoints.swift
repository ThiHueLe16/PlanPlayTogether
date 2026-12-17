import Foundation

/// The plan calls of this feature (contract §6).
enum PlanEndpoints {
    static func plans(_ page: PageRequest) -> Endpoint<CursorPage<PlanSummary>> {
        Endpoint(.get, "/plans", query: page.queryItems)
    }

    /// (idem): one key per create form, reused for every retry.
    static func create(_ body: CreatePlanBody, idempotencyKey: IdempotencyKey) -> Endpoint<PlanDetail> {
        Endpoint(.post, "/plans", body: body, idempotencyKey: idempotencyKey)
    }

    static func detail(planId: String) -> Endpoint<PlanDetail> {
        Endpoint(.get, "/plans/\(planId)")
    }

    static func members(planId: String) -> Endpoint<[PlanMember]> {
        Endpoint(.get, "/plans/\(planId)/members")
    }
}
