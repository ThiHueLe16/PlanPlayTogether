/// Changing a plan (owner) and my membership in it.
protocol PlanSettingsRepository: Sendable {
    /// `409 VERSION_CONFLICT` when the plan changed since `body.version`.
    func updatePlan(id: String, _ body: UpdatePlanBody) async throws(APIError) -> PlanDetail

    func deletionPreview(planId: String) async throws(APIError) -> DeletionPreview

    /// `confirmTitle` must equal the plan's title (surrounding spaces ignored), else `422 CONFIRMATION_MISMATCH`.
    func deletePlan(id: String, confirmTitle: String) async throws(APIError) -> DeletionResult

    /// Plans I deleted that can still be restored, newest deletion first.
    func deletedPlans() async throws(APIError) -> [DeletedPlan]

    /// `410 PLAN_PURGED` once the 30 days are over.
    func restorePlan(id: String) async throws(APIError) -> PlanDetail

    /// `409 MEMBER_HAS_OPEN_BALANCE` or `409 OWNER_MUST_TRANSFER` when I can't leave yet.
    func leavePlan(id: String) async throws(APIError)

    /// Owner only; the same balance rule as leaving.
    func removeMember(planId: String, userId: String) async throws(APIError)

    /// Owner only; I become a member.
    func transferOwnership(planId: String, newOwnerId: String) async throws(APIError)

    /// Any member adds someone without an account yet, by name.
    func addGuest(planId: String, displayName: String) async throws(APIError) -> PlanMember

    /// Whoever added the guest, or the owner (else `403 FORBIDDEN`).
    func renameGuest(planId: String, guestId: String, displayName: String) async throws(APIError) -> PlanMember

    /// Whoever added the guest, or the owner; `409 GUEST_IN_USE` while they are in an expense.
    func removeGuest(planId: String, guestId: String) async throws(APIError)
}
