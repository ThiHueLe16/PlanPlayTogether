struct LivePlanSettingsRepository: PlanSettingsRepository {
    let api: APIClient

    func updatePlan(id: String, _ body: UpdatePlanBody) async throws(APIError) -> PlanDetail {
        try await api.send(PlanSettingsEndpoints.update(planId: id, body))
    }

    func deletionPreview(planId: String) async throws(APIError) -> DeletionPreview {
        try await api.send(PlanSettingsEndpoints.deletionPreview(planId: planId))
    }

    func deletePlan(id: String, confirmTitle: String) async throws(APIError) -> DeletionResult {
        try await api.send(PlanSettingsEndpoints.delete(planId: id, confirmTitle: confirmTitle))
    }

    func deletedPlans() async throws(APIError) -> [DeletedPlan] {
        try await api.send(PlanSettingsEndpoints.deleted())
    }

    func restorePlan(id: String) async throws(APIError) -> PlanDetail {
        try await api.send(PlanSettingsEndpoints.restore(planId: id))
    }

    func leavePlan(id: String) async throws(APIError) {
        _ = try await api.send(PlanSettingsEndpoints.leave(planId: id))
    }

    func removeMember(planId: String, userId: String) async throws(APIError) {
        _ = try await api.send(PlanSettingsEndpoints.removeMember(planId: planId, userId: userId))
    }

    func transferOwnership(planId: String, newOwnerId: String) async throws(APIError) {
        _ = try await api.send(PlanSettingsEndpoints.transferOwnership(planId: planId, newOwnerId: newOwnerId))
    }
}
