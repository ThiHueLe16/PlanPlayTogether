import UIKit
import UserNotifications

/// iOS's push callbacks: the device token, a notification arriving while the app is open, and a tap on one.
/// Created by iOS before the app's container: a token that arrives earlier waits until `connect(_:)`.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    let router = NotificationRouter()
    let chatOnScreen = ChatOnScreen()

    private var registrar: PushRegistrar?
    private var pendingToken: Data?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Before launching ends, or the tap that launched the app is missed.
        UNUserNotificationCenter.current().delegate = self
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-open-notification"), index + 1 < arguments.count,
           let target = NotificationTarget(launchArgument: arguments[index + 1]) {
            router.open(target)
        }
        #endif
        return true
    }

    func connect(_ registrar: PushRegistrar) {
        guard self.registrar !== registrar else { return }
        self.registrar = registrar
        if let token = pendingToken {
            pendingToken = nil
            Task { await registrar.received(deviceToken: token) }
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        guard let registrar else {
            pendingToken = deviceToken
            return
        }
        Task { await registrar.received(deviceToken: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        // No token (e.g. no APNs on this device): the app works without pushes; tried again on the next activation.
    }

    // MARK: UNUserNotificationCenterDelegate

    /// While the app is open: shown as a banner, except a chat message for the chat on screen, and nothing while
    /// signed out (it was for the previous user).
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let target = NotificationTarget(userInfo: notification.request.content.userInfo)
        let shows = await MainActor.run {
            guard registrar?.isSignedIn == true else { return false }
            return !(target.map { chatOnScreen.covers($0) } ?? false)
        }
        return shows ? [.banner, .list, .sound, .badge] : []
    }

    /// Tapped: the plans screen opens the target.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let target = NotificationTarget(userInfo: response.notification.request.content.userInfo) else { return }
        await MainActor.run { router.open(target) }
    }
}
