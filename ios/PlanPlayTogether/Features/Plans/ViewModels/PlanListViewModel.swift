import Foundation
import Observation

/// My plans: the first page on load, more pages as the list scrolls, pull to refresh.
@MainActor
@Observable
final class PlanListViewModel {
    private(set) var state: AsyncState<[PlanSummary]> = .idle
    private(set) var isLoadingMore = false
    /// A failed refresh or next page while the list is shown: the list stays, this says why it didn't update.
    private(set) var listProblem: String?

    @ObservationIgnored private let repository: any PlansRepository
    @ObservationIgnored private var nextCursor: String?
    /// Bumped by every first-page load: a next page that arrives after it belongs to the old list.
    @ObservationIgnored private var listGeneration = 0
    @ObservationIgnored private var isLoadingFirstPage = false
    /// Plans found to be gone: an answer that was already on its way can't bring them back.
    @ObservationIgnored private var removedIds: Set<String> = []

    init(repository: any PlansRepository) {
        self.repository = repository
    }

    var hasMore: Bool { nextCursor != nil }

    /// The first page; shows the spinner only while there is nothing to show yet.
    func load() async {
        listGeneration += 1
        let generation = listGeneration
        isLoadingFirstPage = true
        if state.value == nil { state = .loading }
        do {
            let page = try await repository.plans(PageRequest())
            guard generation == listGeneration else { return }
            isLoadingFirstPage = false
            nextCursor = page.nextCursor
            listProblem = nil
            state = .loaded(visible(page.items, after: []))
        } catch {
            guard generation == listGeneration else { return }
            isLoadingFirstPage = false
            guard let presentation = ErrorPresentation(error) else {
                if state.value == nil { state = .idle }
                return
            }
            if state.value == nil {
                state = .failed(presentation)
            } else {
                listProblem = presentation.message
            }
        }
    }

    /// Called when the last row appears. Not while the first page reloads: its cursor would be the old list's.
    func loadMore() async {
        guard let cursor = nextCursor, !isLoadingMore, !isLoadingFirstPage, state.value != nil else { return }
        let generation = listGeneration
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let page = try await repository.plans(PageRequest(cursor: cursor))
            guard generation == listGeneration, nextCursor == cursor, let current = state.value else { return }
            nextCursor = page.nextCursor
            listProblem = nil
            state = .loaded(current + visible(page.items, after: current))
        } catch {
            guard generation == listGeneration else { return }
            listProblem = ErrorPresentation(error)?.message
        }
    }

    /// A plan I just created or joined: a new one goes to the top (newest joined first), one already listed is
    /// updated where it is. Before the list ever loaded, it loads instead (a one-plan list would hide the rest).
    func show(_ plan: PlanDetail) async {
        removedIds.remove(plan.id)
        guard let plans = state.value else {
            await load()
            return
        }
        if plans.contains(where: { $0.id == plan.id }) {
            update(plan)
        } else {
            state = .loaded([plan.summary] + plans)
        }
    }

    /// Fresher data from the plan's screen (unread count, balance) for its row.
    func update(_ plan: PlanDetail) {
        guard let plans = state.value, let index = plans.firstIndex(where: { $0.id == plan.id }) else { return }
        var updated = plans
        updated[index] = plan.summary
        state = .loaded(updated)
    }

    /// A plan that turned out to be gone (deleted, or I'm no longer a member).
    func remove(planId: String) {
        removedIds.insert(planId)
        guard let plans = state.value else { return }
        state = .loaded(plans.filter { $0.id != planId })
    }

    /// New items that are neither listed already nor known to be gone.
    private func visible(_ items: [PlanSummary], after current: [PlanSummary]) -> [PlanSummary] {
        var seen = Set(current.map(\.id)).union(removedIds)
        return items.filter { seen.insert($0.id).inserted }
    }
}
