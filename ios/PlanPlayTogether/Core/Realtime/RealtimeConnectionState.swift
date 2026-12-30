/// The socket's state, for a "Connecting…" hint in the UI.
enum RealtimeConnectionState: Hashable, Sendable {
    /// No subscriptions, so no connection.
    case idle
    case connecting
    case connected
    /// Lost the connection; trying again after a pause.
    case reconnecting
    /// Paused while the app is in the background.
    case suspended
}
