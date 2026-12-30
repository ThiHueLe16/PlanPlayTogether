import os
@testable import PlanPlayTogether

final class MockNotificationsRepository: NotificationsRepository {
    enum Call: Hashable, Sendable {
        case register(String, PushEnvironment)
        case unregister(String)
        case settings(String)
        case setMuted(String, Bool)
    }

    typealias DeviceHandler = @Sendable () async throws(APIError) -> Void
    typealias SettingsHandler = @Sendable () async throws(APIError) -> PlanNotificationSettings
    typealias MuteHandler = @Sendable (Bool) async throws(APIError) -> PlanNotificationSettings

    private let calls = OSAllocatedUnfairLock<[Call]>(initialState: [])
    private let onRegister: DeviceHandler
    private let onUnregister: DeviceHandler
    private let onSettings: SettingsHandler
    private let onMute: MuteHandler

    init(
        onRegister: @escaping DeviceHandler = {},
        onUnregister: @escaping DeviceHandler = {},
        onSettings: @escaping SettingsHandler = { PlanNotificationSettings(muted: false) },
        onMute: @escaping MuteHandler = { PlanNotificationSettings(muted: $0) }
    ) {
        self.onRegister = onRegister
        self.onUnregister = onUnregister
        self.onSettings = onSettings
        self.onMute = onMute
    }

    var log: [Call] { calls.withLock { $0 } }

    func registerDevice(token: String, environment: PushEnvironment) async throws(APIError) {
        calls.withLock { $0.append(.register(token, environment)) }
        try await onRegister()
    }

    func unregisterDevice(token: String) async throws(APIError) {
        calls.withLock { $0.append(.unregister(token)) }
        try await onUnregister()
    }

    func planSettings(planId: String) async throws(APIError) -> PlanNotificationSettings {
        calls.withLock { $0.append(.settings(planId)) }
        return try await onSettings()
    }

    func setMuted(planId: String, muted: Bool) async throws(APIError) -> PlanNotificationSettings {
        calls.withLock { $0.append(.setMuted(planId, muted)) }
        return try await onMute(muted)
    }
}
