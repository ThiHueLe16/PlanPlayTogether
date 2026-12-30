import Foundation

/// A socket that fails every call, as if offline.
final class OfflineWebSocketConnection: WebSocketConnection {
    func send(_ text: String) async throws {
        throw URLError(.notConnectedToInternet)
    }

    func receive() async throws -> Data {
        throw URLError(.notConnectedToInternet)
    }

    func close() {}
}
