import Foundation
import Testing
@testable import PlanPlayTogether

struct ChatTimelineTests {
    private let one = ChatTestData.text("m-01", minute: 1)
    private let two = ChatTestData.text("m-02", minute: 2)
    private let three = ChatTestData.text("m-03", minute: 3)
    private let four = ChatTestData.text("m-04", minute: 4)

    @Test func theNewestPageIsShownOldestFirst() {
        let timeline = ChatTimeline(newest: ChatTestData.page([one, two, three], nextCursor: "c1"))

        #expect(timeline.messages.map(\.id) == ["m-01", "m-02", "m-03"])
        #expect(timeline.newest?.id == "m-03")
        #expect(timeline.hasOlder)
    }

    @Test func aMessageDeliveredTwiceIsShownOnce() {
        var timeline = ChatTimeline(newest: ChatTestData.page([one, two]))

        let first = timeline.insert(three)
        let second = timeline.insert(three)

        #expect(first)
        #expect(!second)

        #expect(timeline.messages.map(\.id) == ["m-01", "m-02", "m-03"])
    }

    @Test func aLateMessageTakesItsPlaceByTime() {
        var timeline = ChatTimeline(newest: ChatTestData.page([one, three]))

        timeline.insert(two)

        #expect(timeline.messages.map(\.id) == ["m-01", "m-02", "m-03"])
    }

    @Test func messagesAtTheSameInstantAreOrderedById() {
        let a = ChatTestData.text("m-a", minute: 5)
        let b = ChatTestData.text("m-b", minute: 5)
        var timeline = ChatTimeline(newest: ChatTestData.page([]))

        timeline.insert(b)
        timeline.insert(a)

        #expect(timeline.messages.map(\.id) == ["m-a", "m-b"])
    }

    @Test func aFresherCopyReplacesTheOldOne() {
        var timeline = ChatTimeline(newest: ChatTestData.page([one]))
        let edited = ChatTestData.text("m-01", body: "Fresh", minute: 1)

        timeline.insert(edited)

        #expect(timeline.messages == [edited])
    }

    @Test func olderPagesGoBeforeAndMoveTheCursor() {
        var timeline = ChatTimeline(newest: ChatTestData.page([three, four], nextCursor: "c1"))

        timeline.appendOlder(ChatTestData.page([one, two], nextCursor: nil))

        #expect(timeline.messages.map(\.id) == ["m-01", "m-02", "m-03", "m-04"])
        #expect(!timeline.hasOlder)
    }

    @Test func aNewestPageThatReachesWhatIsLoadedIsMerged() {
        var timeline = ChatTimeline(newest: ChatTestData.page([two, three], nextCursor: "c-old"))
        timeline.appendOlder(ChatTestData.page([one], nextCursor: "c-older"))

        let anyNew = timeline.merge(newest: ChatTestData.page([three, four], nextCursor: "c-x"), anchorId: "m-03")

        #expect(anyNew)
        #expect(timeline.messages.map(\.id) == ["m-01", "m-02", "m-03", "m-04"])
        #expect(timeline.olderCursor == "c-older")
    }

    @Test func aNewestPageWithNothingNewChangesNothing() {
        var timeline = ChatTimeline(newest: ChatTestData.page([one, two]))

        let anyNew = timeline.merge(newest: ChatTestData.page([one, two]), anchorId: "m-02")

        #expect(!anyNew)
    }

    @Test func aNewestPageAfterAGapReplacesTheTimeline() {
        var timeline = ChatTimeline(newest: ChatTestData.page([one, two]))

        timeline.merge(newest: ChatTestData.page([three, four], nextCursor: "c-gap"), anchorId: "m-02")

        // Showing 1, 2, 3, 4 would hide the messages missed between 2 and 3.
        #expect(timeline.messages.map(\.id) == ["m-03", "m-04"])
        #expect(timeline.olderCursor == "c-gap")
    }

    @Test func aMessageThatArrivedLiveDuringTheReloadDoesNotHideAGap() {
        var timeline = ChatTimeline(newest: ChatTestData.page([one, two]))
        // Asked with m-02 newest; m-04 arrived live before the answer, which holds 3 and 4 and has more.
        timeline.insert(four)

        timeline.merge(newest: ChatTestData.page([three, four], nextCursor: "c-gap"), anchorId: "m-02")

        #expect(timeline.messages.map(\.id) == ["m-03", "m-04"])
        #expect(timeline.olderCursor == "c-gap")
    }

    @Test func aWholeHistoryPageIsMergedEvenWithoutOverlap() {
        var timeline = ChatTimeline(newest: ChatTestData.page([one]))

        timeline.merge(newest: ChatTestData.page([two, three], nextCursor: nil), anchorId: "m-01")

        #expect(timeline.messages.map(\.id) == ["m-01", "m-02", "m-03"])
    }

    @Test func findsMyMessageByClientMsgIdInAnyCase() {
        let timeline = ChatTimeline(newest: ChatTestData.page([ChatTestData.text("m-1", clientMsgId: "ABC-1")]))

        #expect(timeline.contains(clientMsgId: "abc-1"))
        #expect(!timeline.contains(clientMsgId: "abc-2"))
    }
}
