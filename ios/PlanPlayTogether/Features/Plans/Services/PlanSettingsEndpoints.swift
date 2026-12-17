import Foundation

/// The calls that change a plan or my place in it (contract §6).
enum PlanSettingsEndpoints {
    static func update(planId: String, _ body: UpdatePlanBody) -> Endpoint<PlanDetail> {
        Endpoint(.patch, "/plans/\(planId)", body: body)
    }

    static func deletionPreview(planId: String) -> Endpoint<DeletionPreview> {
        Endpoint(.get, "/plans/\(planId)/deletion-preview")
    }

    static func delete(planId: String, confirmTitle: String) -> Endpoint<DeletionResult> {
        Endpoint(.delete, "/plans/\(planId)", body: DeletePlanBody(confirmTitle: confirmTitle))
    }

    static func deleted() -> Endpoint<[DeletedPlan]> {
        Endpoint(.get, "/plans/deleted")
    }

    static func restore(planId: String) -> Endpoint<PlanDetail> {
        Endpoint(.post, "/plans/\(planId)/restore")
    }

    static func leave(planId: String) -> Endpoint<EmptyResponse> {
        Endpoint(.post, "/plans/\(planId)/leave")
    }

    static func removeMember(planId: String, userId: String) -> Endpoint<EmptyResponse> {
        Endpoint(.delete, "/plans/\(planId)/members/\(userId)")
    }

    static func transferOwnership(planId: String, newOwnerId: String) -> Endpoint<EmptyResponse> {
        Endpoint(.post, "/plans/\(planId)/transfer-ownership", body: TransferOwnershipBody(newOwnerId: newOwnerId))
    }
}
