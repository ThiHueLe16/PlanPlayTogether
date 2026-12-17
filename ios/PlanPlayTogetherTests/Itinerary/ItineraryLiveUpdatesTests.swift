import Foundation
import Testing
@testable import PlanPlayTogether

/// The itinerary and an open event refetch when the plan's activity topic says something changed.
@MainActor
struct ItineraryLiveUpdatesTests {
    private let topic = PlanTopics.activity(planId: ItineraryFixtures.context.planId)

    private func follow(_ follow: @escaping @MainActor () async -> Void, _ realtime: FakeRealtimeClient) async throws -> Task<Void, Never> {
        let runner = Task { await follow() }
        try await eventually("subscribed") { await realtime.subscriberCount(topic) == 1 }
        return runner
    }

    @Test func theItineraryRefetchesOnChangesThatConcernIt() async throws {
        let repository = MockItineraryRepository()
        let realtime = FakeRealtimeClient()
        let viewModel = ItineraryViewModel(context: ItineraryFixtures.context, repository: repository, realtime: realtime)
        await viewModel.load()
        let runner = try await follow({ await viewModel.followActivity() }, realtime)
        defer { runner.cancel() }

        await realtime.deliver(.message(ChatTestData.activity(.settlementChanged)), to: topic)
        await realtime.deliver(.message(ChatTestData.activity(.eventChanged, entityId: "e-1")), to: topic)
        try await eventually("a refetch") { repository.calls.itineraryLoads == 2 }

        await realtime.deliver(.message(ChatTestData.activity(.expenseChanged)), to: topic)
        try await eventually("another refetch") { repository.calls.itineraryLoads == 3 }
    }

    @Test func theItineraryRefetchesAfterAReconnect() async throws {
        let repository = MockItineraryRepository()
        let realtime = FakeRealtimeClient()
        let viewModel = ItineraryViewModel(context: ItineraryFixtures.context, repository: repository, realtime: realtime)
        await viewModel.load()
        let runner = try await follow({ await viewModel.followActivity() }, realtime)
        defer { runner.cancel() }

        await realtime.deliver(.subscribed, to: topic)

        try await eventually("a refetch") { repository.calls.itineraryLoads == 2 }
    }

    @Test func aBurstOfSignalsDuringALoadCostsOneMoreLoad() async throws {
        let gate = Gate()
        let loads = CallCounter()
        let repository = MockItineraryRepository(onItinerary: { () throws(APIError) in
            loads.increment()
            if loads.value == 2 { await gate.pass() }
            return ItineraryFixtures.itinerary
        })
        let realtime = FakeRealtimeClient()
        let viewModel = ItineraryViewModel(context: ItineraryFixtures.context, repository: repository, realtime: realtime)
        await viewModel.load()
        let runner = try await follow({ await viewModel.followActivity() }, realtime)
        defer { runner.cancel() }

        await realtime.deliver(.message(ChatTestData.activity(.eventChanged)), to: topic)
        await gate.waitUntilReached()
        for _ in 0..<5 {
            await realtime.deliver(.message(ChatTestData.activity(.eventChanged)), to: topic)
        }
        try await Task.sleep(for: .milliseconds(50))
        gate.open()

        try await eventually("the follow-up load") { loads.value == 3 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(loads.value == 3)
    }

    @Test func anOpenEventRefetchesWhenSomeoneElseChangesIt() async throws {
        let repository = MockItineraryRepository()
        let realtime = FakeRealtimeClient()
        let viewModel = EventDetailViewModel(
            eventId: ItineraryFixtures.dinner.id, context: ItineraryFixtures.context, repository: repository,
            currentUser: MockCurrentUser(id: "u-anna"), uploader: MockMediaUploader(), realtime: realtime)
        await viewModel.load()
        let runner = try await follow({ await viewModel.followActivity() }, realtime)
        defer { runner.cancel() }

        // Another event, and my own change (already shown): no refetch.
        await realtime.deliver(.message(ChatTestData.activity(.eventChanged, entityId: "e-other")), to: topic)
        await realtime.deliver(
            .message(ChatTestData.activity(.eventChanged, entityId: ItineraryFixtures.dinner.id, actor: "u-anna")), to: topic)
        await realtime.deliver(
            .message(ChatTestData.activity(.eventChanged, entityId: ItineraryFixtures.dinner.id.uppercased())), to: topic)

        try await eventually("a refetch") { repository.calls.eventLoads == 2 }
        try await Task.sleep(for: .milliseconds(30))
        #expect(repository.calls.eventLoads == 2)
    }

    @Test func anOpenEventDeletedBySomeoneElseCloses() async throws {
        let loads = CallCounter()
        let repository = MockItineraryRepository(onEvent: { _ throws(APIError) in
            loads.increment()
            if loads.value > 1 { throw ServerErrors.make(.eventNotFound, status: 404) }
            return ItineraryFixtures.dinnerDetail
        })
        let realtime = FakeRealtimeClient()
        let viewModel = EventDetailViewModel(
            eventId: ItineraryFixtures.dinner.id, context: ItineraryFixtures.context, repository: repository,
            currentUser: MockCurrentUser(id: "u-anna"), uploader: MockMediaUploader(), realtime: realtime)
        await viewModel.load()
        let runner = try await follow({ await viewModel.followActivity() }, realtime)
        defer { runner.cancel() }

        await realtime.deliver(.message(ChatTestData.activity(.eventChanged, entityId: ItineraryFixtures.dinner.id)), to: topic)

        try await eventually("gone") { await viewModel.isGone }
    }
}
