import Foundation
import Testing
@testable import PlanPlayTogether

struct TypingTrackerTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func aSignalCountsForAFewSeconds() {
        var tracker = TypingTracker()

        tracker.noteTyping(ChatFixtures.ben, at: start)

        #expect(tracker.names(at: start.addingTimeInterval(4.9)) == ["Ben Okafor"])
        #expect(tracker.names(at: start.addingTimeInterval(5)) == [])
    }

    @Test func aNewerSignalExtendsItAndAMessageEndsIt() {
        var tracker = TypingTracker()
        tracker.noteTyping(ChatFixtures.maya, at: start)
        tracker.noteTyping(ChatFixtures.ben, at: start)
        tracker.noteTyping(ChatFixtures.ben, at: start.addingTimeInterval(3))

        #expect(tracker.names(at: start.addingTimeInterval(6)) == ["Ben Okafor"])

        tracker.stopped(ChatFixtures.ben.id)
        #expect(tracker.names(at: start.addingTimeInterval(6)) == [])
    }
}
