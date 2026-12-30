/// The parts of iOS's notification center the app uses; faked in tests and with sample data.
protocol NotificationCenterClient: Sendable {
    func permission() async -> NotificationPermission

    /// Shows the system prompt (only while `.notDetermined`; afterwards iOS answers at once). `true` when allowed.
    func requestPermission() async -> Bool

    /// The number on the app icon; 0 hides it.
    func setBadgeCount(_ count: Int) async

    /// Clears this app's notifications from Notification Center and the lock screen.
    func removeDeliveredNotifications() async
}
