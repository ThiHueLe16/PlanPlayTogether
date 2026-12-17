import Foundation
import os
@testable import PlanPlayTogether

/// Hands out a new `FakeWebSocket` per connect and lets tests wait for the n-th one.
final class FakeWebSocketConnector: WebSocketConnector {
    private let opened = OSAllocatedUnfairLock<[(socket: FakeWebSocket, at: ContinuousClock.Instant)]>(initialState: [])

    var count: Int { opened.withLock { $0.count } }

    /// When each connection was opened, to measure reconnect pauses.
    var openedAt: [ContinuousClock.Instant] { opened.withLock { $0.map(\.at) } }

    func connect(to url: URL) -> any WebSocketConnection {
        let socket = FakeWebSocket()
        opened.withLock { $0.append((socket, .now)) }
        return socket
    }

    /// The `index`-th connection (0-based), waiting up to 2 s for it to be opened.
    func connection(_ index: Int) async throws -> FakeWebSocket {
        try await eventually("connection \(index) opened") { self.count > index }
        return opened.withLock { $0[index].socket }
    }
}
