import Foundation
import Observation

/// One expense: what was paid and by whom, the rate it was converted at, who shares it and how; changing or
/// deleting it (its creator, its payer or the plan's owner).
@MainActor
@Observable
final class ExpenseDetailViewModel {
    let expenseId: String
    let context: PlanContext
    private(set) var detail: AsyncState<ExpenseDetail> = .idle
    private(set) var myId: String?
    private(set) var isDeleting = false
    /// Set once I deleted it (the screen closes).
    private(set) var isDeleted = false
    /// Someone else deleted it meanwhile (the screen closes).
    private(set) var isGone = false
    /// A refused change (alert).
    var problem: String?

    /// Opened from a list, a deleted expense closes the screen; opened from an old link, the screen says so.
    @ObservationIgnored private let closesWhenGone: Bool
    @ObservationIgnored private let repository: any ExpensesRepository
    @ObservationIgnored private let currentUser: any CurrentUserProvider
    @ObservationIgnored private let realtime: (any RealtimeClient)?
    @ObservationIgnored private let refresher = CoalescedRefresh()
    @ObservationIgnored private let onChanged: @MainActor () -> Void
    @ObservationIgnored private var generation = 0

    /// - Parameter onChanged: the expense was edited or is gone; the list should reload.
    init(
        expenseId: String,
        context: PlanContext,
        repository: any ExpensesRepository,
        currentUser: any CurrentUserProvider,
        realtime: (any RealtimeClient)? = nil,
        closesWhenGone: Bool = true,
        onChanged: @escaping @MainActor () -> Void = {}
    ) {
        self.closesWhenGone = closesWhenGone
        self.expenseId = expenseId
        self.context = context
        self.repository = repository
        self.currentUser = currentUser
        self.realtime = realtime
        self.onChanged = onChanged
    }

    var canChange: Bool {
        detail.value?.canChange(myId: myId, isOwner: context.isOwner) ?? false
    }

    /// My share, when I'm one of the participants.
    var myShare: Money? {
        guard let myId else { return nil }
        return detail.value?.splits.first { $0.user.id == myId }?.share
    }

    func load() async {
        async let detailDone: Void = loadDetail()
        async let meDone: Void = loadMe()
        _ = await (detailDone, meDone)
    }

    /// The form saved a newer version.
    func apply(_ expense: ExpenseDetail) {
        generation += 1
        detail = .loaded(expense)
        onChanged()
    }

    func delete() async {
        guard !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await repository.deleteExpense(id: expenseId)
            isDeleted = true
        } catch where error.code == .expenseNotFound {
            // Already gone (also when only the answer to an earlier try was lost).
            isDeleted = true
        } catch {
            problem = Self.message(for: error)
        }
    }

    /// Refetches the expense when it changed (also on another device) and after every (re)subscription.
    func followActivity() async {
        guard let realtime else { return }
        let stream = await realtime.subscribe(PlanTopics.activity(planId: context.planId))
        do {
            for try await event in stream {
                guard !isGone, !isDeleted else { return }
                if case .message(let data) = event {
                    guard let signal = PlanActivity.decode(data), concerns(signal) else { continue }
                }
                Task { await refresher.run { await self.loadDetail() } }
            }
        } catch {}
    }

    private func concerns(_ signal: PlanActivity) -> Bool {
        switch signal.type {
        case .expenseChanged:
            return signal.entityId == nil || signal.entityId?.lowercased() == expenseId.lowercased()
        case .eventChanged:
            return detail.value?.summary.eventId != nil   // its title is shown
        case .memberChanged, .planDeleted:
            return true   // a former member's name, or the plan gone
        default:
            return false
        }
    }

    private func loadDetail() async {
        generation += 1
        let started = generation
        if detail.value == nil { detail = .loading }
        do {
            let expense = try await repository.expense(id: expenseId)
            guard started == generation else { return }
            detail = .loaded(expense)
        } catch {
            guard started == generation else { return }
            if error.code == .expenseNotFound {
                if !closesWhenGone, detail.value == nil {
                    detail = .failed(Self.deleted)
                    return
                }
                isGone = true
                onChanged()
                return
            }
            if ExpensesViewModel.isUnavailable(error) {
                detail = .failed(ExpensesViewModel.unavailable)
                return
            }
            guard detail.value == nil, let presentation = ErrorPresentation(error) else { return }
            detail = .failed(presentation)
        }
    }

    private func loadMe() async {
        guard myId == nil else { return }
        myId = try? await currentUser.userId()
    }

    private static func message(for error: APIError) -> String? {
        switch error.code {
        case .expenseHasFormerMember:
            String(localized: "Someone who shares this expense has left the plan, so it can't be deleted.")
        case .forbidden:
            String(localized: "Only the person who added it, the one who paid or the plan's owner can delete it.")
        case .notPlanMember, .planNotFound:
            String(localized: "This plan was deleted, or you're no longer a member.")
        default:
            ErrorPresentation(error)?.message
        }
    }

    static let deleted = ErrorPresentation(
        title: String(localized: "Deleted"),
        message: String(localized: "This expense was deleted."),
        canRetry: false)
}
