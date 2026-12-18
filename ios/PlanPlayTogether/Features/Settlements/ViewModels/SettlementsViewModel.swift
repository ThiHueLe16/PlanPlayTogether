import Foundation
import Observation

/// The plan's payments, newest first, in three groups: waiting for me to confirm, waiting for someone else, and
/// everything decided. Pages through the list and refetches when a payment or the members change.
@MainActor
@Observable
final class SettlementsViewModel {
    static let refetchSignals: Set<PlanActivityType> = [.settlementChanged, .memberChanged, .planDeleted]

    let context: PlanContext
    private(set) var state: AsyncState<[Settlement]> = .idle
    private(set) var myId: String?
    private(set) var refreshProblem: String?
    private(set) var isLoadingMore = false
    private(set) var moreProblem: String?

    @ObservationIgnored private let services: SettlementServices
    @ObservationIgnored private let refresher = CoalescedRefresh()
    @ObservationIgnored private var nextCursor: String?
    @ObservationIgnored private var generation = 0

    init(context: PlanContext, services: SettlementServices) {
        self.context = context
        self.services = services
    }

    var hasMore: Bool { nextCursor != nil }

    /// Pending payments to me: only I can confirm or reject them.
    var waitingForMe: [Settlement] {
        (state.value ?? []).filter { $0.isPending && $0.isTo(myId) }
    }

    /// Pending payments someone else decides on (mine, or between two others).
    var waitingForOthers: [Settlement] {
        (state.value ?? []).filter { $0.isPending && !$0.isTo(myId) }
    }

    var history: [Settlement] {
        (state.value ?? []).filter { !$0.isPending }
    }

    /// Loads the first page again (also after a change).
    func load() async {
        generation += 1
        let started = generation
        if state.value == nil { state = .loading }
        do {
            if myId == nil { myId = try await services.currentUser.userId() }
            let page = try await services.repository.settlements(
                planId: context.planId, status: nil, page: PageRequest())
            guard started == generation else { return }
            refreshProblem = nil
            moreProblem = nil
            nextCursor = page.nextCursor
            state = .loaded(page.items)
        } catch {
            guard started == generation else { return }
            if SettlementProblems.isUnavailable(error) {
                state = .failed(SettlementProblems.unavailable)
                return
            }
            guard let presentation = ErrorPresentation(error) else { return }
            if state.value == nil {
                state = .failed(presentation)
            } else {
                refreshProblem = presentation.message
            }
        }
    }

    func loadMore() async {
        guard !isLoadingMore, let cursor = nextCursor, let loaded = state.value else { return }
        let started = generation
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let page = try await services.repository.settlements(
                planId: context.planId, status: nil, page: PageRequest(cursor: cursor))
            guard started == generation else { return }
            moreProblem = nil
            nextCursor = page.nextCursor
            let known = Set(loaded.map(\.id))
            state = .loaded(loaded + page.items.filter { !known.contains($0.id) })
        } catch {
            guard started == generation else { return }
            moreProblem = ErrorPresentation(error)?.message
        }
    }

    /// A payment was decided from its sheet: show the new state at once, then reload.
    func apply(_ settlement: Settlement) async {
        if var items = state.value, let index = items.firstIndex(where: { $0.id == settlement.id }) {
            items[index] = settlement
            state = .loaded(items)
        }
        await load()
    }

    func followActivity() async {
        let stream = await services.realtime.subscribe(PlanTopics.activity(planId: context.planId))
        do {
            for try await event in stream {
                if case .message(let data) = event {
                    guard let signal = PlanActivity.decode(data), Self.refetchSignals.contains(signal.type) else { continue }
                }
                Task { await refresher.run { await self.load() } }
            }
        } catch {}
    }
}
