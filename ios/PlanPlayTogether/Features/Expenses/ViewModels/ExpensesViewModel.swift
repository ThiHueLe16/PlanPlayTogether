import Foundation
import Observation

/// A plan's expenses (or one event's), newest first, with where I stand on top for the whole plan. Refetches when
/// the plan's money changes.
@MainActor
@Observable
final class ExpensesViewModel {
    static let pageSize = 30
    /// The signals that change what this screen shows.
    static let refetchSignals: Set<PlanActivityType> = [
        .expenseChanged, .balancesChanged, .settlementChanged, .memberChanged, .eventChanged, .planDeleted,
    ]

    let context: PlanContext
    /// Only this event's expenses (no balances then: they are the plan's).
    let eventId: String?
    private(set) var expenses: AsyncState<[ExpenseSummary]> = .idle
    private(set) var balances: AsyncState<Balances> = .idle
    /// The plan's total spending (plan level only, like the balances).
    private(set) var spending: AsyncState<PlanSpending> = .idle
    private(set) var nextCursor: String?
    private(set) var isLoadingMore = false
    private(set) var moreProblem: String?
    /// A failed refresh while the list is shown: it stays, this says why it didn't update.
    private(set) var refreshProblem: String?
    /// Said after an expense was deleted (alert).
    var notice: String?

    @ObservationIgnored private let repository: any ExpensesRepository
    @ObservationIgnored private let realtime: (any RealtimeClient)?
    @ObservationIgnored private let refresher = CoalescedRefresh()
    @ObservationIgnored private var generation = 0

    init(
        context: PlanContext, eventId: String? = nil, repository: any ExpensesRepository,
        realtime: (any RealtimeClient)? = nil
    ) {
        self.context = context
        self.eventId = eventId
        self.repository = repository
        self.realtime = realtime
    }

    var hasMore: Bool { nextCursor != nil }

    /// Nobody else is in the plan: the balances list every other active member, even at 0 (contract §8; guests,
    /// once they exist, will be listed too). Then there is nothing to balance, and the screen shows only what was spent. Unknown until loaded.
    var isSolo: Bool { balances.value?.me.members.isEmpty == true }

    /// The first page, the balances and the total (again); pages loaded further down are dropped.
    func load() async {
        generation += 1
        let started = generation
        async let listDone: Void = loadFirstPage(started)
        if eventId == nil {
            async let balancesDone: Void = loadBalances(started)
            async let spendingDone: Void = loadSpending(started)
            _ = await (listDone, balancesDone, spendingDone)
        } else {
            await listDone
        }
    }

    func loadMore() async {
        guard !isLoadingMore, let cursor = nextCursor, expenses.value != nil else { return }
        isLoadingMore = true
        moreProblem = nil
        defer { isLoadingMore = false }
        let started = generation
        do {
            let page = try await repository.expenses(
                planId: context.planId, eventId: eventId, page: PageRequest(cursor: cursor, limit: Self.pageSize))
            // A refresh meanwhile starts the list over: this page belongs to the old one.
            guard started == generation, cursor == nextCursor, let loaded = expenses.value else { return }
            let known = Set(loaded.map(\.id))
            expenses = .loaded(loaded + page.items.filter { !known.contains($0.id) })
            nextCursor = page.nextCursor
        } catch {
            guard started == generation, cursor == nextCursor else { return }
            moreProblem = ErrorPresentation(error)?.message
        }
    }

    /// Follows the plan's change signals while the screen is shown; returns when the calling task is cancelled.
    func followActivity() async {
        guard let realtime else { return }
        let stream = await realtime.subscribe(PlanTopics.activity(planId: context.planId))
        do {
            for try await event in stream {
                if case .message(let data) = event {
                    guard let signal = PlanActivity.decode(data), Self.refetchSignals.contains(signal.type) else { continue }
                }
                Task { await refresher.run { await self.load() } }
            }
        } catch {
            // Refused (no longer a member) or signed out: the next load says so.
        }
    }

    /// I deleted an expense from its screen: gone from the list at once, then everything reloads.
    func expenseDeleted(id: String, title: String) async {
        if let list = expenses.value {
            expenses = .loaded(list.filter { $0.id != id })
        }
        notice = String(localized: "\u{201C}\(title)\u{201D} was deleted. Balances are updated.")
        await load()
    }

    /// Someone else deleted the expense while it was open.
    func expenseGone(title: String) async {
        notice = String(localized: "\u{201C}\(title)\u{201D} was deleted by someone else.")
        await load()
    }

    private func loadFirstPage(_ started: Int) async {
        if expenses.value == nil { expenses = .loading }
        do {
            let page = try await repository.expenses(
                planId: context.planId, eventId: eventId, page: PageRequest(limit: Self.pageSize))
            guard started == generation else { return }
            refreshProblem = nil
            expenses = .loaded(page.items)
            nextCursor = page.nextCursor
        } catch {
            guard started == generation else { return }
            if Self.isUnavailable(error) {
                expenses = .failed(Self.unavailable)
                return
            }
            guard let presentation = ErrorPresentation(error) else { return }
            if expenses.value == nil {
                expenses = .failed(presentation)
            } else {
                refreshProblem = presentation.message
            }
        }
    }

    private func loadBalances(_ started: Int) async {
        if balances.value == nil { balances = .loading }
        do {
            let loaded = try await repository.balances(planId: context.planId)
            guard started == generation else { return }
            balances = .loaded(loaded)
        } catch {
            guard started == generation, balances.value == nil, let presentation = ErrorPresentation(error) else { return }
            balances = .failed(Self.isUnavailable(error) ? Self.unavailable : presentation)
        }
    }

    private func loadSpending(_ started: Int) async {
        if spending.value == nil { spending = .loading }
        do {
            let loaded = try await repository.spending(planId: context.planId)
            guard started == generation else { return }
            spending = .loaded(loaded)
        } catch {
            guard started == generation, spending.value == nil, let presentation = ErrorPresentation(error) else { return }
            spending = .failed(Self.isUnavailable(error) ? Self.unavailable : presentation)
        }
    }

    static func isUnavailable(_ error: APIError) -> Bool {
        [.notPlanMember, .planNotFound, .planPurged].contains(error.code)
    }

    static let unavailable = ErrorPresentation(
        title: String(localized: "Plan not available"),
        message: String(localized: "This plan was deleted, or you're no longer a member."),
        canRetry: false)
}
