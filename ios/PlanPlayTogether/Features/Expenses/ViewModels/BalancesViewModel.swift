import Foundation
import Observation

/// Who owes whom in the plan: me with each member, and every open pair in the group. Strict pairwise; only
/// confirmed payments count. Refetches when the plan's money changes.
@MainActor
@Observable
final class BalancesViewModel {
    static let refetchSignals: Set<PlanActivityType> = [
        .balancesChanged, .settlementChanged, .memberChanged, .planDeleted,
    ]

    let context: PlanContext
    private(set) var state: AsyncState<Balances> = .idle
    private(set) var refreshProblem: String?
    /// "You" in the group's pairs.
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

    /// Members I'm square with come last.
    var openMembers: [MemberBalance] {
        state.value?.me.members.filter { !$0.net.isZero } ?? []
    }

    var settledMembers: [MemberBalance] {
        state.value?.me.members.filter(\.net.isZero) ?? []
    }

    func load() async {
        generation += 1
        let started = generation
        if state.value == nil { state = .loading }
        if myId == nil, let currentUser { myId = try? await currentUser.userId() }
        do {
            let balances = try await repository.balances(planId: context.planId)
            guard started == generation else { return }
            refreshProblem = nil
            state = .loaded(balances)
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
