import Foundation
import Observation

/// "Who paid what": the plan's total, and for each person their part, what they paid so far and what is still open.
/// I come first, then everyone else by name. Refetches when the plan's money changes.
@MainActor
@Observable
final class PlanSpendingViewModel {
    static let refetchSignals: Set<PlanActivityType> = [
        .expenseChanged, .balancesChanged, .settlementChanged, .memberChanged, .planDeleted,
    ]

    let context: PlanContext
    private(set) var state: AsyncState<PlanSpending> = .idle
    private(set) var refreshProblem: String?
    /// "You" in the list.
    private(set) var myId: String?

    @ObservationIgnored private let repository: any ExpensesRepository
    @ObservationIgnored private let currentUser: (any CurrentUserProvider)?
    @ObservationIgnored private let realtime: (any RealtimeClient)?
    @ObservationIgnored private let refresher = CoalescedRefresh()
    @ObservationIgnored private var generation = 0

    init(
        context: PlanContext, repository: any ExpensesRepository, currentUser: (any CurrentUserProvider)? = nil,
        realtime: (any RealtimeClient)? = nil
    ) {
        self.context = context
        self.repository = repository
        self.currentUser = currentUser
        self.realtime = realtime
    }

    /// Me first, then by name; former members last.
    var people: [PersonSpending] {
        guard let members = state.value?.members else { return [] }
        return members.sorted { lhs, rhs in
            let left = (lhs.user.id == myId ? 0 : lhs.user.isFormerMember ? 2 : 1)
            let right = (rhs.user.id == myId ? 0 : rhs.user.isFormerMember ? 2 : 1)
            if left != right { return left < right }
            let byName = lhs.user.name.localizedStandardCompare(rhs.user.name)
            return byName == .orderedSame ? lhs.user.id < rhs.user.id : byName == .orderedAscending
        }
    }

    func isMe(_ person: PersonSpending) -> Bool { person.user.id == myId }

    func load() async {
        generation += 1
        let started = generation
        if state.value == nil { state = .loading }
        if myId == nil, let currentUser { myId = try? await currentUser.userId() }
        do {
            let spending = try await repository.spending(planId: context.planId)
            guard started == generation else { return }
            refreshProblem = nil
            state = .loaded(spending)
        } catch {
            guard started == generation else { return }
            if ExpensesViewModel.isUnavailable(error) {
                state = .failed(ExpensesViewModel.unavailable)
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
        } catch {}
    }
}
