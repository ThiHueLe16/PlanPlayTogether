import Foundation

/// Heart-beats, timeouts and reconnect pauses of `WebSocketClient`.
struct RealtimeTiming: Sendable {
    /// Offered for both directions in CONNECT (the server offers 10 s / 10 s).
    var heartbeat: Duration = .seconds(10)
    /// How long to wait for CONNECTED.
    var connectTimeout: Duration = .seconds(10)
    /// The connection counts as dead after this many silent incoming heart-beat intervals. Spring's broker can
    /// leave ~2 intervals between heart-beats right after a message (it skips a tick), so 2 would be too tight.
    var missedHeartbeats = 3
    var reconnectBase: Duration = .seconds(1)
    var reconnectMax: Duration = .seconds(30)
    /// A connection that lasted this long resets the backoff; shorter ones (e.g. an ERROR right after CONNECTED)
    /// keep growing it.
    var healthyAfter: Duration = .seconds(30)
    /// How long the socket stays open after the last subscription ended, so switching screens doesn't reconnect.
    var linger: Duration = .seconds(3)

    static let standard = RealtimeTiming()

    /// The pause before reconnect attempt `attempt` (1, 2, …): doubling from `reconnectBase` up to `reconnectMax`,
    /// with ±20 % jitter so many clients don't reconnect in lockstep after a server restart.
    func reconnectDelay(attempt: Int) -> Duration {
        let doubled = reconnectBase * (1 << min(max(attempt - 1, 0), 16))
        return min(doubled, reconnectMax) * Double.random(in: 0.8...1.2)
    }

    var heartbeatMilliseconds: Int {
        Self.milliseconds(heartbeat)
    }

    static func milliseconds(_ duration: Duration) -> Int {
        let (seconds, attoseconds) = duration.components
        return Int(seconds) * 1000 + Int(attoseconds / 1_000_000_000_000_000)
    }
}
