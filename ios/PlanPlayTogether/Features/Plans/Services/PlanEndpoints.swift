import Foundation

/// The plan calls of this feature (contract §6).
enum PlanEndpoints {
    static func plans(_ page: PageRequest) -> Endpoint<CursorPage<PlanSummary>> {
        Endpoint(.get, "/plans", query: page.queryItems)
    }

    static func create(_ body: CreatePlanBody) -> Endpoint<PlanDetail> {
        Endpoint(.post, "/plans", body: body)
    }

    static func detail(planId: String) -> Endpoint<PlanDetail> {
        Endpoint(.get, "/plans/\(planId)")
    }

    static func members(planId: String) -> Endpoint<[PlanMember]> {
        Endpoint(.get, "/plans/\(planId)/members")
    }
}
