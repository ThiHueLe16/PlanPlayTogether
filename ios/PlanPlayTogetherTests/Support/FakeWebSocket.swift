import Foundation
import os
@testable import PlanPlayTogether

/// One scripted WebSocket: the test plays the server with `deliver(_:)` / `drop()` and reads what the client sent.
final class FakeWebSocket: WebSocketConnection {
    private struct State {
        var inbox: [Data] = []
        var waiter: CheckedContinuation<Data, any Error>?
        var isClosed = false
        var sent: [String] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    var isClosed: Bool { state.withLock { $0.isClosed } }

    /// Every frame the client sent, heart-beats left out.
    var sentFrames: [StompFrame] {
        state.withLock { $0.sent }.flatMap { (try? StompWireFormat.decode(Data($0.utf8))) ?? [] }
    }

    var sentHeartbeats: Int {
        state.withLock { $0.sent.filter { $0 == StompWireFormat.heartbeat }.count }
    }

    func frames(_ command: String) -> [StompFrame] {
        sentFrames.filter { $0.command == command }
    }

    /// SUBSCRIBE frames of features (the client's own `/user/queue/errors` subscription left out).
    var topicSubscribes: [StompFrame] {
        frames("SUBSCRIBE").filter { $0[header: "destination"] != WebSocketClient.userErrorsDestination }
    }

    // MARK: Server side

    func deliver(_ frame: StompFrame) {
        deliver(Data(StompWireFormat.encode(frame).utf8))
    }

    func deliver(_ data: Data) {
        state.withLock { state in
            if let waiter = state.waiter {
                state.waiter = nil
                waiter.resume(returning: data)
            } else {
                state.inbox.append(data)
            }
        }
    }

    /// The network goes away.
    func drop() {
        close()
    }

    // MARK: WebSocketConnection

    func send(_ text: String) async throws {
        try state.withLock { state in
            guard !state.isClosed else { throw URLError(.networkConnectionLost) }
            state.sent.append(text)
        }
    }

    func receive() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            state.withLock { state in
                if !state.inbox.isEmpty {
                    continuation.resume(returning: state.inbox.removeFirst())
                } else if state.isClosed {
                    continuation.resume(throwing: URLError(.networkConnectionLost))
                } else {
                    state.waiter = continuation
                }
            }
        }
    }

    func close() {
        state.withLock { state in
            state.isClosed = true
            state.waiter?.resume(throwing: URLError(.networkConnectionLost))
            state.waiter = nil
        }
    }
}
