/// What the user allowed in iOS Settings for this app's notifications.
enum NotificationPermission: Hashable, Sendable {
    /// Never asked yet: only the system prompt can turn them on.
    case notDetermined
    /// Turned off: only the Settings app can turn them on again.
    case denied
    /// On (also provisional or ephemeral).
    case allowed
}
