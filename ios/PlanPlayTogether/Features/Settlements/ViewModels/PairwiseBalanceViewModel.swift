import Foundation
import Observation

/// Where I stand with one person, every expense and confirmed payment behind it, and every payment between us
/// (the one waiting for confirmation, and those rejected or cancelled), each of which opens its detail. I can settle up when I owe them, nothing is pending and they are still in the plan.
/// Refetches when the plan's money or members change.
@MainActor
@Observable
final class PairwiseBalanceViewModel {
    static let refetchSignals: Set<PlanActivityType> = [
        .settlementChanged, .expenseChanged, .balancesChanged, .memberChanged, .planDeleted,
    ]
    /// The payments between us are looked for in at most this many pages of the plan's payments (newest first).
    static let maxPaymentPages = 10

    let context: PlanContext
    /// The other person, as the screen was opened with (until the server's answer arrives).
    let counterparty: UserSummary
    private(set) var state: AsyncState<PairwiseBalance> = .idle
    /// Every payment between us, in either direction, newest first.
    private(set) var payments: [Settlement] = []
    private(set) var myId: String?
    private(set) var refreshProblem: String?
    /// Something to tell the user once (a payment was sent, or one was already waiting).
    var notice: String?

    @ObservationIgnored private let services: SettlementServices
    @ObservationIgnored private let refresher = CoalescedRefresh()
    @ObservationIgnored private var generation = 0

    init(context: PlanContext, counterparty: UserSummary, services: SettlementServices) {
        self.context = context
        self.counterparty = counterparty
        self.services = services
    }

    /// The payment between us waiting for confirmation (one at most).
    var pending: Settlement? { payments.first(where: \.isPending) }

    /// Payments that didn't change the balance: rejected or cancelled (confirmed ones are lines of the balance).
    var unsettledPayments: [Settlement] {
        payments.filter { !$0.isPending && $0.status != .confirmed }
    }

    /// The payment behind a line of the balance, when it is one.
    func payment(for item: PairwiseItem) -> Settlement? {
        guard item.type == .settlement else { return nil }
        return payments.first { $0.id.lowercased() == item.itemId.lowercased() }
    }

    /// The other person, as the server last described them.
    var person: UserSummary { state.value?.with ?? counterparty }

    /// What I owe them, when I do.
    var owed: Money? {
        guard let net = state.value?.net, net.isNegative else { return nil }
        return net.magnitude
    }

    var canSettleUp: Bool {
        owed != nil && pending == nil && !person.isFormerMember && !person.isGuest
    }

    /// Why "Settle up" isn't offered although I owe them.
    var settleUpBlocker: String? {
        guard owed != nil else { return nil }
        if pending != nil { return String(localized: "A payment between you is waiting for confirmation.") }
        if person.isFormerMember { return String(localized: "\(person.name) has left the plan.") }
        if person.isGuest {
            return String(localized: "\(person.name) hasn't joined yet. Invite them to settle up.")
        }
        return nil
    }

    func load() async {
        generation += 1
        let started = generation
        if state.value == nil { state = .loading }
        do {
            if myId == nil { myId = try await services.currentUser.userId() }
            async let pair = services.repository.pairwise(planId: context.planId, userId: counterparty.id)
            async let ours = findPayments()
            let (loadedPair, loadedPayments) = try await (pair, ours)
            guard started == generation else { return }
            refreshProblem = nil
            payments = loadedPayments
            state = .loaded(loadedPair)
        } catch let error as APIError {
            guard started == generation else { return }
            show(error)
        } catch {
            guard started == generation, state.value == nil, let presentation = ErrorPresentation(error) else { return }
            state = .failed(presentation)
        }
    }

    /// The settle-up sheet closed after sending (or after finding a payment already waiting).
    func settleUpFinished(notice: String?) async {
        self.notice = notice
        await load()
    }

    /// A payment was confirmed, rejected or cancelled from its sheet.
    func settlementChanged() async {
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

    /// There is no "payments between two people": they are picked from the plan's payments.
    private func findPayments() async throws(APIError) -> [Settlement] {
        guard let myId else { return [] }
        var found: [Settlement] = []
        var page = PageRequest(limit: PageRequest.maxLimit)
        for _ in 0..<Self.maxPaymentPages {
            let answer = try await services.repository.settlements(planId: context.planId, status: nil, page: page)
            found += answer.items.filter { $0.isBetween(myId, and: counterparty.id) }
            guard let next = answer.nextPage(limit: PageRequest.maxLimit) else { break }
            page = next
        }
        return found
    }

    private func show(_ error: APIError) {
        if SettlementProblems.isUnavailable(error) {
            state = .failed(SettlementProblems.unavailable)
            return
        }
        if error.code == .userNotFound {
            state = .failed(ErrorPresentation(
                title: String(localized: "Not in this plan"),
                message: String(localized: "This person was never a member of the plan."), canRetry: false))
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
