/// Asking iOS for this device's APNs token (it arrives in the app delegate) and giving it back.
@MainActor
protocol RemoteNotificationRegistration {
    func register()
    /// Retires the token: pushes sent to it no longer arrive.
    func unregister()
}
