import os

/// Sample data and previews: a permission that changes only when asked, no system prompt, no icon badge.
final class PreviewNotificationCenter: NotificationCenterClient {
    private let state: OSAllocatedUnfairLock<NotificationPermission>
    /// What "asking" turns `.notDetermined` into.
    private let answer: Bool

    init(_ permission: NotificationPermission = .allowed, answer: Bool = true) {
        state = OSAllocatedUnfairLock(initialState: permission)
        self.answer = answer
    }

    func permission() async -> NotificationPermission {
        state.withLock { $0 }
    }

    func requestPermission() async -> Bool {
        state.withLock { permission in
            if permission == .notDetermined { permission = answer ? .allowed : .denied }
            return permission == .allowed
        }
    }

    func setBadgeCount(_ count: Int) async {}

    func removeDeliveredNotifications() async {}
}
