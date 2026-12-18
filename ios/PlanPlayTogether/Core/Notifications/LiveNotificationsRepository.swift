struct LiveNotificationsRepository: NotificationsRepository {
    let api: APIClient

    func registerDevice(token: String, environment: PushEnvironment) async throws(APIError) {
        _ = try await api.send(NotificationEndpoints.registerDevice(
            RegisterDeviceBody(token: token, environment: environment)))
    }

    func unregisterDevice(token: String) async throws(APIError) {
        _ = try await api.send(NotificationEndpoints.unregisterDevice(UnregisterDeviceBody(token: token)))
    }

    func planSettings(planId: String) async throws(APIError) -> PlanNotificationSettings {
        try await api.send(NotificationEndpoints.planSettings(planId: planId))
    }

    func setMuted(planId: String, muted: Bool) async throws(APIError) -> PlanNotificationSettings {
        try await api.send(NotificationEndpoints.updatePlanSettings(
            planId: planId, PlanNotificationSettings(muted: muted)))
    }
}
