import os
@testable import PlanPlayTogether

/// Consumes a subscription stream in the background and remembers what it delivered and how it ended.
final class EventRecorder: Sendable {
    enum End: Equatable, Sendable {
        case finished
        case failed(RealtimeError)
    }

    private struct State {
        var events: [RealtimeEvent] = []
        var end: End?
        var task: Task<Void, Never>?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    var events: [RealtimeEvent] { state.withLock { $0.events } }
    var end: End? { state.withLock { $0.end } }
    var subscribedCount: Int { events.filter { $0 == .subscribed }.count }

    init(_ stream: AsyncThrowingStream<RealtimeEvent, any Error>) {
        let task = Task { [state] in
            do {
                for try await event in stream {
                    state.withLock { $0.events.append(event) }
                }
                state.withLock { $0.end = .finished }
            } catch let error as RealtimeError {
                state.withLock { $0.end = .failed(error) }
            } catch {
                state.withLock { $0.end = .finished }
            }
        }
        state.withLock { $0.task = task }
    }

    /// Stops consuming: the client sees the subscription end.
    func cancel() {
        state.withLock { $0.task }?.cancel()
    }
}
