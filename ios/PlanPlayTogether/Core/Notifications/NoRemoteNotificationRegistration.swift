/// Sample data and previews: no token is ever asked for.
struct NoRemoteNotificationRegistration: RemoteNotificationRegistration {
    func register() {}
    func unregister() {}
}
