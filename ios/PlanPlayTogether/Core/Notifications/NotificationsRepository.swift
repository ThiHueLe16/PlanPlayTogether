/// This device's push registration and the per-plan mute.
protocol NotificationsRepository: Sendable {
    /// `token`: lower-case hex. Moves a token someone else registered on this device to me.
    func registerDevice(token: String, environment: PushEnvironment) async throws(APIError)

    /// Succeeds also for a token the server doesn't know.
    func unregisterDevice(token: String) async throws(APIError)

    func planSettings(planId: String) async throws(APIError) -> PlanNotificationSettings

    func setMuted(planId: String, muted: Bool) async throws(APIError) -> PlanNotificationSettings
}
