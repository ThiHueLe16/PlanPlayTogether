/// Holds a scripted answer until the test opens it, and tells the test when the answer was reached.
final class Gate: Sendable {
    private let arrivals: AsyncStream<Void>
    private let arrived: AsyncStream<Void>.Continuation
    private let releases: AsyncStream<Void>
    private let released: AsyncStream<Void>.Continuation

    init() {
        (arrivals, arrived) = AsyncStream.makeStream()
        (releases, released) = AsyncStream.makeStream()
    }

    /// Called by the scripted transport: signals arrival, then waits for `open()`.
    func pass() async {
        arrived.yield()
        for await _ in releases { return }
    }

    func waitUntilReached() async {
        for await _ in arrivals { return }
    }

    func open() {
        released.yield()
    }
}
