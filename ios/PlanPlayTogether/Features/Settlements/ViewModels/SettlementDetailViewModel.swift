import Foundation
import Observation

/// One payment: its amount, proof and note, and what I may do with it while it waits for confirmation (contract
/// §8). The person paid (creditor) confirms or rejects it; the person who paid (debtor) cancels it. Confirming and
/// rejecting each keep one `Idempotency-Key`, so a retry after a lost answer doesn't decide twice.
/// Built from a `Settlement` value. There is no "get one payment", so `refresh()` looks it up in the plan's list:
/// for a new proof link (they expire) and for the real state after a decision made elsewhere.
@MainActor
@Observable
final class SettlementDetailViewModel {
    /// Payments are looked up in at most this many pages, newest first.
    static let maxLookupPages = 10

    private(set) var settlement: Settlement
    let context: PlanContext
    private(set) var myId: String?
    /// Who I am couldn't be found out, so no action can be offered yet.
    private(set) var startProblem: String?
    private(set) var isWorking = false
    private(set) var isRefreshing = false
    /// Decided elsewhere, and not looked up since: the status shown may be old and no action is offered.
    private(set) var isOutdated = false
    /// The payment no longer exists (or the plan is gone).
    private(set) var isGone = false
    /// A refused action (alert).
    var problem: String?
    /// Why the rejection wasn't sent (shown in the reject sheet).
    private(set) var rejectProblem: String?

    @ObservationIgnored private let services: SettlementServices
    @ObservationIgnored private let confirmKey: IdempotencyKey
    @ObservationIgnored private let rejectKey: IdempotencyKey
    @ObservationIgnored private let onChanged: @MainActor (Settlement) async -> Void

    /// - Parameter onChanged: the payment changed (or turned out to have changed elsewhere), as far as known: the
    ///   screens behind update and reload.
    init(
        settlement: Settlement,
        context: PlanContext,
        services: SettlementServices,
        confirmKey: IdempotencyKey = IdempotencyKey(),
        rejectKey: IdempotencyKey = IdempotencyKey(),
        onChanged: @escaping @MainActor (Settlement) async -> Void = { _ in }
    ) {
        self.settlement = settlement
        self.context = context
        self.services = services
        self.confirmKey = confirmKey
        self.rejectKey = rejectKey
        self.onChanged = onChanged
    }

    /// I was paid.
    var isCreditor: Bool { settlement.isTo(myId) }
    /// I paid.
    var isDebtor: Bool { settlement.isFrom(myId) }

    private var isActionable: Bool { settlement.isPending && !isOutdated && !isGone }
    var canDecide: Bool { isCreditor && isActionable }
    var canCancel: Bool { isDebtor && isActionable }

    /// The status as shown: not "waiting" once it is known to have changed elsewhere.
    var statusLabel: String {
        if isGone { return String(localized: "No longer available") }
        if isOutdated { return String(localized: "Changed elsewhere") }
        return settlement.status.label
    }

    func start() async {
        guard myId == nil else { return }
        do {
            myId = try await services.currentUser.userId()
            startProblem = nil
        } catch {
            startProblem = ErrorPresentation(error)?.message
        }
    }

    /// Looks the payment up again: a fresh proof link and its current state.
    func refresh() async {
        guard !isRefreshing, !isWorking else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            guard let found = try await lookUp() else {
                isGone = true
                return
            }
            settlement = found
            isOutdated = false
        } catch {
            if SettlementProblems.isUnavailable(error) {
                isGone = true
                problem = SettlementProblems.unavailable.message
            } else {
                problem = ErrorPresentation(error)?.message
            }
        }
    }

    func confirm() async {
        guard case .failed(let message) = await perform(.confirm) else { return }
        problem = message
        await refreshIfOutdated()
    }

    /// - Returns: whether the reject sheet should close (rejected, or nothing left to reject).
    @discardableResult
    func reject(reason: String) async -> Bool {
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        rejectProblem = Self.reasonProblem(trimmed)
        guard rejectProblem == nil else { return false }
        switch await perform(.reject(reason: trimmed)) {
        case .done:
            return true
        case .ignored:
            return false
        case .failed(let message):
            // Once there is nothing left to reject, the sheet closes and the detail says why.
            if !isActionable {
                problem = message
                await refreshIfOutdated()
                return true
            }
            rejectProblem = message
            return false
        }
    }

    func cancel() async {
        guard case .failed(let message) = await perform(.cancel) else { return }
        problem = message
        await refreshIfOutdated()
    }

    /// Decided elsewhere: show what it is now.
    private func refreshIfOutdated() async {
        guard isOutdated, !isGone else { return }
        let message = problem
        await refresh()
        problem = message ?? problem   // the alert keeps saying why
    }

    static func reasonProblem(_ trimmedReason: String) -> String? {
        if trimmedReason.isEmpty { return String(localized: "Say why, so they can check.") }
        if trimmedReason.unicodeScalars.count > SettlementDraft.maxNoteLength {
            return String(localized: "At most \(SettlementDraft.maxNoteLength) characters.")
        }
        return nil
    }

    private enum Action {
        case confirm
        case reject(reason: String)
        case cancel
    }

    private enum Outcome {
        case done
        /// Another action is still running.
        case ignored
        /// `nil` when there is nothing to show (cancelled).
        case failed(String?)
    }

    private func perform(_ action: Action) async -> Outcome {
        guard !isWorking, !isRefreshing else { return .ignored }
        isWorking = true
        defer { isWorking = false }
        let id = settlement.id
        do {
            switch action {
            case .confirm:
                settlement = try await services.repository.confirm(id: id, idempotencyKey: confirmKey)
            case .reject(let reason):
                settlement = try await services.repository.reject(id: id, reason: reason, idempotencyKey: rejectKey)
            case .cancel:
                settlement = try await services.repository.cancel(id: id)
            }
            await onChanged(settlement)
            return .done
        } catch {
            let message = message(for: error, action: action)
            if !isActionable { await onChanged(settlement) }
            return .failed(message)
        }
    }

    /// The payment as the plan's list has it now, `nil` when it isn't there any more.
    private func lookUp() async throws(APIError) -> Settlement? {
        var page = PageRequest(limit: PageRequest.maxLimit)
        for _ in 0..<Self.maxLookupPages {
            let answer = try await services.repository.settlements(planId: context.planId, status: nil, page: page)
            if let match = answer.items.first(where: { $0.id == settlement.id }) { return match }
            guard let next = answer.nextPage(limit: PageRequest.maxLimit) else { return nil }
            page = next
        }
        return nil
    }

    private func message(for error: APIError, action: Action) -> String? {
        switch error.code {
        case .invalidSettlementTransition:
            isOutdated = true
            return String(localized: "This payment was already confirmed, rejected or cancelled meanwhile.")
        case .settlementNotFound:
            isGone = true
            return String(localized: "This payment no longer exists.")
        case .idempotencyKeyReused:
            isOutdated = true
            return String(localized: "An earlier try already rejected this payment, with the reason you gave then.")
        case .requestInProgress:
            return String(localized: "An earlier try is still being handled. Try again in a moment.")
        case .forbidden:
            if case .cancel = action {
                return String(localized: "Only \(settlement.from.name) can cancel this payment.")
            }
            return String(localized: "Only \(settlement.to.name) can confirm or reject this payment.")
        case .notPlanMember, .planNotFound, .planPurged:
            isGone = true
            return SettlementProblems.unavailable.message
        case .validationFailed:
            return error.serverError?.fieldErrors.first?.message ?? ErrorPresentation(error)?.message
        default:
            return ErrorPresentation(error)?.message
        }
    }
}
