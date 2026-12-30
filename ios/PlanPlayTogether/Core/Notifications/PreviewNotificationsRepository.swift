import os

/// Sample data: registrations go nowhere, mutes are remembered while the app runs.
final class PreviewNotificationsRepository: NotificationsRepository {
    private let muted = OSAllocatedUnfairLock<Set<String>>(initialState: [])

    init(mutedPlanIds: Set<String> = []) {
        muted.withLock { $0 = mutedPlanIds }
    }

    func registerDevice(token: String, environment: PushEnvironment) async throws(APIError) {}

    func unregisterDevice(token: String) async throws(APIError) {}

    func planSettings(planId: String) async throws(APIError) -> PlanNotificationSettings {
        PlanNotificationSettings(muted: muted.withLock { $0.contains(planId) })
    }

    func setMuted(planId: String, muted isMuted: Bool) async throws(APIError) -> PlanNotificationSettings {
        muted.withLock { if isMuted { $0.insert(planId) } else { $0.remove(planId) } }
        return PlanNotificationSettings(muted: isMuted)
    }
}
