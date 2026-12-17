import Foundation

/// Never connects: for SwiftUI previews, which must never reach a server.
struct OfflineWebSocketConnector: WebSocketConnector {
    func connect(to url: URL) -> any WebSocketConnection {
        OfflineWebSocketConnection()
    }
}
