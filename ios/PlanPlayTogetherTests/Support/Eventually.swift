import Foundation

/// Polls `condition` until it holds, failing after `timeout`. For state reached by background tasks.
func eventually(
    _ what: String, timeout: Duration = .seconds(2), _ condition: @Sendable () async -> Bool
) async throws {
    let deadline = ContinuousClock.now + timeout
    while !(await condition()) {
        guard ContinuousClock.now < deadline else { throw TimedOut(description: "Timed out waiting for \(what)") }
        try await Task.sleep(for: .milliseconds(5))
    }
}
