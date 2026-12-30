import Foundation
import Observation

/// My plans: the first page on load, more pages as the list scrolls, pull to refresh. Ordered and filtered by the
/// server (contract §6, "Plan list order"): smart by date on open, the user can change the sort and the status.
@MainActor
@Observable
final class PlanListViewModel {
    private(set) var state: AsyncState<[PlanSummary]> = .idle
    private(set) var isLoadingMore = false
    /// A failed refresh or next page while the list is shown: the list stays, this says why it didn't update.
    private(set) var listProblem: String?
    private(set) var sort: PlanListSort = .smart
    private(set) var status: PlanStatusFilter = .all
    /// A new sort or status is loading; the previous list stays until it arrives.
    private(set) var isReordering = false

    @ObservationIgnored private let repository: any PlansRepository
    /// My local calendar day, read at each first-page load.
    @ObservationIgnored private let today: @Sendable () -> CalendarDate
    /// The order of the shown list: its next pages are asked with exactly this one (the cursor belongs to it).
    @ObservationIgnored private var order: PlanListOrder
    @ObservationIgnored private var reorders = 0
    @ObservationIgnored private var nextCursor: String?
    /// Bumped by every first-page load: a next page that arrives after it belongs to the old list.
    @ObservationIgnored private var listGeneration = 0
    @ObservationIgnored private var isLoadingFirstPage = false
    /// Plans found to be gone: an answer that was already on its way can't bring them back.
    @ObservationIgnored private var removedIds: Set<String> = []

    init(repository: any PlansRepository, today: @escaping @Sendable () -> CalendarDate = { CalendarDate(Date()) }) {
        self.repository = repository
        self.today = today
        self.order = PlanListOrder(sort: .smart, status: .all, today: today())
    }

    /// Reloads the list in the new order.
    func choose(sort: PlanListSort) async {
        guard sort != self.sort else { return }
        self.sort = sort
        await reorder()
    }

    /// Reloads the list with only these plans.
    func choose(status: PlanStatusFilter) async {
        guard status != self.status else { return }
        self.status = status
        await reorder()
    }

    var hasMore: Bool { nextCursor != nil }

    /// The first page; shows the spinner only while there is nothing to show yet. If it fails while a list is
    /// shown, the sort and status go back to that list's (`listProblem` says why).
    func load() async {
        listGeneration += 1
        let generation = listGeneration
        isLoadingFirstPage = true
        if state.value == nil { state = .loading }
        let requested = PlanListOrder(sort: sort, status: status, today: today())
        do {
            let page = try await repository.plans(PageRequest(), order: requested)
            guard generation == listGeneration else { return }
            isLoadingFirstPage = false
            order = requested
            nextCursor = page.nextCursor
            listProblem = nil
            state = .loaded(visible(page.items, after: []))
        } catch {
            guard generation == listGeneration else { return }
            isLoadingFirstPage = false
            if state.value != nil {
                sort = order.sort
                status = order.status
            }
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
            let page = try await repository.plans(PageRequest(cursor: cursor), order: order)
            guard generation == listGeneration, nextCursor == cursor, let current = state.value else { return }
            nextCursor = page.nextCursor
            listProblem = nil
            state = .loaded(current + visible(page.items, after: current))
        } catch {
            guard generation == listGeneration else { return }
            listProblem = ErrorPresentation(error)?.message
        }
    }

    /// A plan I just created or joined: a new one goes where the list's order puts it (not at all if the status
    /// filter leaves it out, or if it belongs after the loaded pages: it comes with them), one already listed is
    /// updated where it is. Before the list ever loaded, it loads instead (a one-plan list would hide the rest).
    func show(_ plan: PlanDetail) async {
        removedIds.remove(plan.id)
        guard let plans = state.value else {
            await load()
            return
        }
        if plans.contains(where: { $0.id == plan.id }) {
            update(plan)
            return
        }
        let summary = plan.summary
        guard order.includes(summary) else { return }
        let index = plans.firstIndex { order.isOrdered(summary, before: $0) } ?? plans.endIndex
        if index == plans.endIndex && hasMore { return }
        var updated = plans
        updated.insert(summary, at: index)
        state = .loaded(updated)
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

    /// Only the latest choice ends the reordering. Whichever load is the last one decides what is shown: a failed
    /// one puts the choice back (see `load()`), so the chips always match the list.
    private func reorder() async {
        reorders += 1
        let mine = reorders
        isReordering = true
        await load()
        guard mine == reorders else { return }
        isReordering = false
    }

    /// New items that are neither listed already nor known to be gone.
    private func visible(_ items: [PlanSummary], after current: [PlanSummary]) -> [PlanSummary] {
        var seen = Set(current.map(\.id)).union(removedIds)
        return items.filter { seen.insert($0.id).inserted }
    }
}
