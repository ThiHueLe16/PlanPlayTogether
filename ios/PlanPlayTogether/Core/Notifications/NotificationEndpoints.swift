/// The push calls (contract §12).
enum NotificationEndpoints {
    static func registerDevice(_ body: RegisterDeviceBody) -> Endpoint<EmptyResponse> {
        Endpoint(.put, "/devices", body: body)
    }

    static func unregisterDevice(_ body: UnregisterDeviceBody) -> Endpoint<EmptyResponse> {
        Endpoint(.post, "/devices/unregister", body: body)
    }

    static func planSettings(planId: String) -> Endpoint<PlanNotificationSettings> {
        Endpoint(.get, "/plans/\(planId)/notifications")
    }

    static func updatePlanSettings(planId: String, _ body: PlanNotificationSettings) -> Endpoint<PlanNotificationSettings> {
        Endpoint(.put, "/plans/\(planId)/notifications", body: body)
    }
}
