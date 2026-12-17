import Foundation

/// Sends one HTTP request. `URLSessionTransport` in the app; a scripted fake in tests.
protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

extension HTTPTransport {
    /// `send`, with every failure mapped to `APIError` (`.cancelled`, or `.transport` with the URL error code).
    func perform(_ request: URLRequest) async throws(APIError) -> (Data, HTTPURLResponse) {
        do {
            try Task.checkCancellation()
            return try await send(request)
        } catch is CancellationError {
            throw .cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw .cancelled
        } catch let error as URLError {
            throw .transport(error.code)
        } catch {
            throw .transport(.unknown)
        }
    }
}
