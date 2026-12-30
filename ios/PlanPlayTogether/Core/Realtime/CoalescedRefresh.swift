/// Runs a refresh one at a time: a refresh asked for while one runs causes exactly one more run after it, however
/// many signals arrived meanwhile (a burst of activity signals costs two requests, not one per signal).
@MainActor
final class CoalescedRefresh {
    private var isRunning = false
    private var runAgain = false

    func run(_ refresh: @MainActor () async -> Void) async {
        if isRunning {
            runAgain = true
            return
        }
        isRunning = true
        defer { isRunning = false }
        repeat {
            runAgain = false
            await refresh()
        } while runAgain && !Task.isCancelled
    }
}
