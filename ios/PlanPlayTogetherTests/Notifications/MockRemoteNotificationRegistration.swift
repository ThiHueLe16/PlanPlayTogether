@testable import PlanPlayTogether

@MainActor
final class MockRemoteNotificationRegistration: RemoteNotificationRegistration {
    private(set) var registrations = 0
    private(set) var unregistrations = 0

    func register() { registrations += 1 }
    func unregister() { unregistrations += 1 }
}
