import Foundation
import Testing
@testable import PlanPlayTogether

struct ChatDraftTests {
    @Test func blankTextCannotBeSent() {
        #expect(!ChatDraft.canSend(""))
        #expect(!ChatDraft.canSend("  \n\t "))
        #expect(ChatDraft.canSend(" hi "))
        #expect(ChatDraft.normalized("  hi\nthere \n") == "hi\nthere")
    }

    @Test func lengthCountsCodePointsLikeTheServer() {
        // 👨‍👩‍👧 is one character in Swift but five code points.
        #expect(ChatDraft.length("👨‍👩‍👧") == 5)
        #expect(ChatDraft.canSend(String(repeating: "a", count: 4000)))
        #expect(!ChatDraft.canSend(String(repeating: "a", count: 4001)))
        #expect(!ChatDraft.canSend(String(repeating: "👨‍👩‍👧", count: 801)))   // 4005 code points
    }

    @Test func theCounterAppearsNearTheLimit() {
        #expect(ChatDraft.remaining(String(repeating: "a", count: 3799)) == nil)
        #expect(ChatDraft.remaining(String(repeating: "a", count: 3800)) == 200)
        #expect(ChatDraft.remaining(String(repeating: "a", count: 4010)) == -10)
    }
}
