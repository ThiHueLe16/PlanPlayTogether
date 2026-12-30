import Observation

/// The notification the user tapped, kept until the signed-in plans screen can open it (also across launching).
@MainActor
@Observable
final class NotificationRouter {
    private(set) var pending: NotificationTarget?

    func open(_ target: NotificationTarget) {
        pending = target
    }

    /// The plans screen takes it once.
    func take() -> NotificationTarget? {
        defer { pending = nil }
        return pending
    }

    /// Signed out: what was tapped for the previous user is dropped.
    func clear() {
        pending = nil
    }
}
