import Foundation

/// For previews: fixed answers, every change succeeds.
struct PreviewPlanSettingsRepository: PlanSettingsRepository {
    var preview = PlanFixtures.deletionPreview
    var deleted = PlanFixtures.deletedPlans

    func updatePlan(id: String, _ body: UpdatePlanBody) async throws(APIError) -> PlanDetail {
        PlanFixtures.lisbonDetail
    }

    func deletionPreview(planId: String) async throws(APIError) -> DeletionPreview {
        preview
    }

    func deletePlan(id: String, confirmTitle: String) async throws(APIError) -> DeletionResult {
        DeletionResult(deletedAt: Date(), purgeAfter: Date().addingTimeInterval(30 * 86_400))
    }

    func deletedPlans() async throws(APIError) -> [DeletedPlan] {
        deleted
    }

    func restorePlan(id: String) async throws(APIError) -> PlanDetail {
        PlanFixtures.lisbonDetail
    }

    func leavePlan(id: String) async throws(APIError) {}

    func removeMember(planId: String, userId: String) async throws(APIError) {}

    func transferOwnership(planId: String, newOwnerId: String) async throws(APIError) {}
}
