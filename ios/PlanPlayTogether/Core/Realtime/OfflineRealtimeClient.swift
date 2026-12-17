/// For SwiftUI previews: never connects, so screens fall back to REST and show no live updates.
struct OfflineRealtimeClient: RealtimeClient {
    func subscribe(_ destination: String) async -> AsyncThrowingStream<RealtimeEvent, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func send<Body: Encodable & Sendable>(_ body: Body, to destination: String) async throws(RealtimeError) {
        throw .notConnected
    }

    func userErrors() async -> AsyncStream<APIServerError> {
        AsyncStream { $0.finish() }
    }

    func stateUpdates() async -> AsyncStream<RealtimeConnectionState> {
        AsyncStream { continuation in
            continuation.yield(.idle)
            continuation.finish()
        }
    }
}
