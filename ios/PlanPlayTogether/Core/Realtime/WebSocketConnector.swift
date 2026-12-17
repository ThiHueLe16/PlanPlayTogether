import Foundation

/// Opens WebSocket connections.
protocol WebSocketConnector: Sendable {
    func connect(to url: URL) -> any WebSocketConnection
}
