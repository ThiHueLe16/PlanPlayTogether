import Foundation

/// A `WebSocketConnection` over `URLSessionWebSocketTask`, offering the STOMP 1.2 sub-protocol.
final class URLSessionWebSocketConnection: WebSocketConnection {
    private let task: URLSessionWebSocketTask

    init(url: URL, session: URLSession) {
        task = session.webSocketTask(with: url, protocols: ["v12.stomp"])
        task.resume()
    }

    func send(_ text: String) async throws {
        try await task.send(.string(text))
    }

    func receive() async throws -> Data {
        switch try await task.receive() {
        case .string(let text): Data(text.utf8)
        case .data(let data): data
        @unknown default: Data()
        }
    }

    func close() {
        task.cancel(with: .normalClosure, reason: nil)
    }
}
