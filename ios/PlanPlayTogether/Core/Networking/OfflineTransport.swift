import Foundation

/// Answers every request with "not connected": for SwiftUI previews, which must never reach a server.
struct OfflineTransport: HTTPTransport {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        throw URLError(.notConnectedToInternet)
    }
}
