import Foundation

/// One open WebSocket. `URLSessionWebSocketConnection` in the app; a scripted fake in tests.
protocol WebSocketConnection: AnyObject, Sendable {
    func send(_ text: String) async throws
    /// The next message (text as UTF-8 bytes); throws once the socket is closed or failed.
    func receive() async throws -> Data
    func close()
}
