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

    func addGuest(planId: String, displayName: String) async throws(APIError) -> PlanMember {
        PlanMember(
            user: UserSummary(id: "g-\(UUID().uuidString.lowercased())", displayName: displayName, isGuest: true),
            role: .member, status: .active, joinedAt: Date(), leftAt: nil, addedBy: PlanFixtures.anna.id)
    }

    func renameGuest(planId: String, guestId: String, displayName: String) async throws(APIError) -> PlanMember {
        PlanMember(
            user: UserSummary(id: guestId, displayName: displayName, isGuest: true), role: .member, status: .active,
            joinedAt: Date(), leftAt: nil, addedBy: PlanFixtures.anna.id)
    }

    func removeGuest(planId: String, guestId: String) async throws(APIError) {}
}
