import os
@testable import PlanPlayTogether

/// A notification permission the test sets, and the icon badges the app asked for.
final class MockNotificationCenter: NotificationCenterClient {
    private let state: OSAllocatedUnfairLock<(
        permission: NotificationPermission, badges: [Int], prompts: Int, removals: Int)>
    private let answer: NotificationPermission

    /// - Parameter answer: what the system prompt turns `.notDetermined` into.
    init(_ permission: NotificationPermission, answer: NotificationPermission = .allowed) {
        state = OSAllocatedUnfairLock(initialState: (permission, [], 0, 0))
        self.answer = answer
    }

    var badges: [Int] { state.withLock { $0.badges } }
    var prompts: Int { state.withLock { $0.prompts } }
    /// How often the delivered notifications were cleared.
    var removals: Int { state.withLock { $0.removals } }

    /// The user changed it in iOS Settings.
    func change(to permission: NotificationPermission) {
        state.withLock { $0.permission = permission }
    }

    func permission() async -> NotificationPermission {
        state.withLock { $0.permission }
    }

    func requestPermission() async -> Bool {
        state.withLock {
            $0.prompts += 1
            if $0.permission == .notDetermined { $0.permission = answer }
            return $0.permission == .allowed
        }
    }

    func setBadgeCount(_ count: Int) async {
        state.withLock { $0.badges.append(count) }
    }

    func removeDeliveredNotifications() async {
        state.withLock { $0.removals += 1 }
    }
}
