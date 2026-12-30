import Foundation
import Observation
import os

/// Keeps the server's list of my devices in step with what the user allowed in iOS Settings (contract §12): the
/// token is registered while notifications are allowed and unregistered once they are turned off. The token is
/// kept in memory only; iOS hands it out again on every launch.
@MainActor
@Observable
final class PushRegistrar {
    /// `nil` until read.
    private(set) var permission: NotificationPermission?

    @ObservationIgnored private let repository: any NotificationsRepository
    @ObservationIgnored private let center: any NotificationCenterClient
    @ObservationIgnored private let remote: any RemoteNotificationRegistration
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let environment: PushEnvironment
    @ObservationIgnored private let signOutTimeout: Duration
    /// Only while signed in is the token sent to the server, and are notifications shown in the app.
    @ObservationIgnored private(set) var isSignedIn = false
    @ObservationIgnored private var token: String?
    /// What the server last heard about a token: registered or unregistered. Only a change is sent again.
    @ObservationIgnored private var reported: (token: String, registered: Bool)?

    static let prePromptShownKey = "notifications.prePromptShown"

    init(
        repository: any NotificationsRepository,
        center: any NotificationCenterClient,
        remote: any RemoteNotificationRegistration,
        defaults: UserDefaults = .standard,
        environment: PushEnvironment = .current,
        signOutTimeout: Duration = .seconds(2)
    ) {
        self.repository = repository
        self.center = center
        self.remote = remote
        self.defaults = defaults
        self.environment = environment
        self.signOutTimeout = signOutTimeout
    }

    /// Signed in (also a restored session): from now on the token goes to the server.
    func signedIn() async {
        isSignedIn = true
        await refresh()
    }

    /// Reads the permission again (it may have changed in Settings) and asks iOS for the token. Call when the app
    /// becomes active.
    func refresh() async {
        permission = await center.permission()
        guard isSignedIn else { return }
        // Also when not allowed: the token is how the server is told to stop. It arrives in `received(deviceToken:)`.
        remote.register()
        if let token { await report(token) }
    }

    /// From the app delegate.
    func received(deviceToken: Data) async {
        // Signed out meanwhile: the token was retired with iOS; the next sign-in asks for a fresh one.
        guard isSignedIn else { return }
        let hex = DeviceToken.hex(deviceToken)
        token = hex
        await report(hex)
    }

    /// Shows the system prompt; a no-op answer once the user decided.
    func requestPermission() async {
        _ = await center.requestPermission()
        await refresh()
    }

    /// Whether to explain notifications before the system prompt (after creating or joining a plan): only while
    /// the system prompt is still possible, and only once.
    var shouldOfferPrompt: Bool {
        permission == .notDetermined && !defaults.bool(forKey: Self.prePromptShownKey)
    }

    func markPrePromptShown() {
        defaults.set(true, forKey: Self.prePromptShownKey)
    }

    /// The number of unread items on the app icon.
    func showUnreadTotal(_ total: Int) async {
        guard isSignedIn else { return }
        await center.setBadgeCount(max(0, total))
    }

    /// Before signing out, while the session still works: tells the server to stop sending to this device (also
    /// when this launch's registration hasn't gone through: an earlier launch may have registered it). Best effort:
    /// the sign-out waits at most `signOutTimeout`, the call itself may finish later.
    func unregisterBeforeSignOut() async {
        guard let token = reported?.token ?? token else { return }
        let repository = repository
        let timeout = signOutTimeout
        let finished = OSAllocatedUnfairLock(initialState: false)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let resumeOnce: @Sendable () -> Void = {
                if finished.withLock({ done in defer { done = true }; return !done }) { continuation.resume() }
            }
            Task {
                try? await repository.unregisterDevice(token: token)
                resumeOnce()
            }
            Task {
                try? await Task.sleep(for: timeout)
                resumeOnce()
            }
        }
    }

    /// Signed out (by the user or by the server): retires the token with iOS, so pushes for the previous user that
    /// are still on their way can't reach this device, and removes what was shown for them (Notification Center,
    /// lock screen, icon badge).
    func signedOut() async {
        isSignedIn = false
        token = nil
        reported = nil
        remote.unregister()
        await center.removeDeliveredNotifications()
        await center.setBadgeCount(0)
    }

    private func report(_ token: String) async {
        guard isSignedIn, let permission else { return }
        let register = permission == .allowed
        if let reported, reported.token == token, reported.registered == register { return }
        do {
            if register {
                try await repository.registerDevice(token: token, environment: environment)
            } else {
                try await repository.unregisterDevice(token: token)
            }
            // Signed out meanwhile: the sign-out already cleared what was reported.
            guard isSignedIn else { return }
            reported = (token, register)
        } catch {
            // Tried again when the app becomes active next time.
        }
    }
}
