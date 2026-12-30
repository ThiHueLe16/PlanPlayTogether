import Foundation
import os
import Testing
@testable import PlanPlayTogether

/// The plan screen's per-section badges: cleared on opening a section, marked seen on the server, kept live.
@MainActor
struct PlanDetailBadgesTests {
    private let planId = PlanFixtures.lisbonDetail.id

    @Test func openingTheItineraryClearsOnlyItsBadgeAndMarksItSeen() async throws {
        var rows: [PlanDetail] = []
        let repository = MockPlansRepository()
        let viewModel = PlanDetailViewModel(
            planId: planId, preloaded: PlanFixtures.lisbonDetail, repository: repository,
            onLoaded: { rows.append($0) })

        viewModel.viewed(.itinerary)

        #expect(viewModel.detail.value?.unread == PlanUnread(chat: 3, itinerary: 0, expenses: 1))
        #expect(rows.last?.summary.unread.total == 4)   // the list row follows
        try await eventually("marked seen") { repository.calls.seen == [.itinerary] }
    }

    @Test func openingTheChatClearsItsBadgeWithoutASeenMarker() async throws {
        let repository = MockPlansRepository()
        let viewModel = PlanDetailViewModel(planId: planId, preloaded: PlanFixtures.lisbonDetail, repository: repository)

        viewModel.viewed(.chat)
        viewModel.viewed(.settings)

        #expect(viewModel.detail.value?.unread == PlanUnread(chat: 0, itinerary: 2, expenses: 1))
        try await Task.sleep(for: .milliseconds(50))
        #expect(repository.calls.seen.isEmpty)   // the chat moves its own read marker
    }

    @Test func comingBackMarksSeenAgainBeforeReloading() async throws {
        let seenFirst = OrderLog()
        let repository = MockPlansRepository(onPlan: { _ throws(APIError) in
            seenFirst.add("load")
            return PlanFixtures.lisbonDetail.with(unread: PlanUnread(chat: 0, itinerary: 0, expenses: 5))
        }, onSeen: { section in seenFirst.add("seen-\(section.rawValue)") })
        let viewModel = PlanDetailViewModel(planId: planId, preloaded: PlanFixtures.lisbonDetail, repository: repository)

        viewModel.viewed(.expenses)
        viewModel.viewed(.expenses, leaving: true)

        try await eventually("reloaded") { repository.calls.planLoads == 1 }
        #expect(seenFirst.entries == ["seen-expenses", "seen-expenses", "load"])
        #expect(viewModel.detail.value?.unread.expenses == 5)   // the server's answer wins once it is in
    }

    @Test func anOpenSectionsBadgeStaysClearedWhateverTheServerSaid() async {
        let repository = MockPlansRepository()   // still answers itinerary: 2 (an answer from before the marker)
        let viewModel = PlanDetailViewModel(planId: planId, preloaded: PlanFixtures.lisbonDetail, repository: repository)

        viewModel.viewed(.itinerary)
        await viewModel.load()

        #expect(viewModel.detail.value?.unread == PlanUnread(chat: 3, itinerary: 0, expenses: 1))
    }

    @Test func onlyAMemberChangeReloadsTheMembersAndOnlyAReSubscriptionReloadsAtAll() async throws {
        let repository = MockPlansRepository()
        let realtime = FakeRealtimeClient()
        let viewModel = PlanDetailViewModel(
            planId: planId, preloaded: PlanFixtures.lisbonDetail, repository: repository, realtime: realtime)
        let activity = PlanTopics.activity(planId: planId)
        let runner = Task { await viewModel.followActivity() }
        defer { runner.cancel() }
        try await eventually("subscribed") { await realtime.subscriberCount(activity) == 1 }

        await realtime.deliver(.subscribed, to: activity)   // the first one: the screen's own load covers it
        try await Task.sleep(for: .milliseconds(50))
        #expect(repository.calls.planLoads == 0)

        await realtime.deliver(.message(ChatTestData.activity(.expenseChanged)), to: activity)
        try await eventually("a reload") { repository.calls.planLoads == 1 }
        #expect(repository.calls.memberLoads == 0)

        await realtime.deliver(.message(ChatTestData.activity(.memberChanged)), to: activity)
        try await eventually("members too") { repository.calls.memberLoads == 1 && repository.calls.planLoads == 2 }

        await realtime.deliver(.subscribed, to: activity)   // reconnected: catch up
        try await eventually("a catch-up reload") { repository.calls.planLoads == 3 }
    }

    @Test func changesAndMessagesReloadTheBadgesButTypingDoesNot() async throws {
        let repository = MockPlansRepository()
        let realtime = FakeRealtimeClient()
        let viewModel = PlanDetailViewModel(
            planId: planId, preloaded: PlanFixtures.lisbonDetail, repository: repository, realtime: realtime)
        let activity = PlanTopics.activity(planId: planId)
        let messages = PlanTopics.messages(planId: planId)
        let runner = Task { await viewModel.followActivity() }
        defer { runner.cancel() }
        try await eventually("subscribed") {
            let signals = await realtime.subscriberCount(activity)
            let chat = await realtime.subscriberCount(messages)
            return signals == 1 && chat == 1
        }

        await realtime.deliver(.message(ChatTestData.activity(.typing)), to: activity)
        try await Task.sleep(for: .milliseconds(50))
        #expect(repository.calls.planLoads == 0)

        await realtime.deliver(.message(ChatTestData.activity(.eventChanged, entityId: "e-1")), to: activity)
        try await eventually("a reload on a change") { repository.calls.planLoads == 1 }

        await realtime.deliver(.message(Data("{}".utf8)), to: messages)
        try await eventually("a reload on a message") { repository.calls.planLoads == 2 }
    }
}

/// The order calls arrived in, from any thread.
private final class OrderLog: Sendable {
    private let log = OSAllocatedUnfairLock(initialState: [String]())
    var entries: [String] { log.withLock { $0 } }
    func add(_ entry: String) { log.withLock { $0.append(entry) } }
}
