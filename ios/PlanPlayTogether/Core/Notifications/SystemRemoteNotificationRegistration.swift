import UIKit

/// `UIApplication.shared`: the token arrives in `AppDelegate`.
struct SystemRemoteNotificationRegistration: RemoteNotificationRegistration {
    func register() {
        UIApplication.shared.registerForRemoteNotifications()
    }

    func unregister() {
        UIApplication.shared.unregisterForRemoteNotifications()
    }
}
