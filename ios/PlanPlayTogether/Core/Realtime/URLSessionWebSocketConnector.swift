import Foundation

struct URLSessionWebSocketConnector: WebSocketConnector {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func connect(to url: URL) -> any WebSocketConnection {
        URLSessionWebSocketConnection(url: url, session: session)
    }
}
