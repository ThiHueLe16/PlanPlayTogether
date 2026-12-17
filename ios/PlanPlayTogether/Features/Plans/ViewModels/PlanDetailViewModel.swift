import Foundation
import Observation

/// One plan's screen: its details and members. Itinerary, chat and expenses hang off it.
@MainActor
@Observable
final class PlanDetailViewModel {
    let planId: String
    private(set) var detail: AsyncState<PlanDetail>
    private(set) var members: AsyncState<[PlanMember]> = .idle

    @ObservationIgnored private let repository: any PlansRepository
    @ObservationIgnored private let onUnavailable: @MainActor (String) -> Void
    @ObservationIgnored private let onLoaded: @MainActor (PlanDetail) -> Void

    /// - Parameters:
    ///   - preloaded: shown at once (just created or joined) while the screen refreshes.
    ///   - onUnavailable: the plan is gone for me (deleted, or I'm no longer a member).
    ///   - onLoaded: fresher data for the plan's row in the list.
    init(
        planId: String,
        preloaded: PlanDetail? = nil,
        repository: any PlansRepository,
        onUnavailable: @escaping @MainActor (String) -> Void = { _ in },
        onLoaded: @escaping @MainActor (PlanDetail) -> Void = { _ in }
    ) {
        self.planId = planId
        self.repository = repository
        self.onUnavailable = onUnavailable
        self.onLoaded = onLoaded
        detail = preloaded.map(AsyncState.loaded) ?? .idle
    }

    func load() async {
        async let detailDone: Void = loadDetail()
        async let membersDone: Void = loadMembers()
        _ = await (detailDone, membersDone)
    }

    /// A fresher plan from its settings (an edit, a transfer, a removal).
    func apply(_ plan: PlanDetail) {
        detail = .loaded(plan)
        onLoaded(plan)
    }

    func loadMembers() async {
        if members.value == nil { members = .loading }
        do {
            members = .loaded(try await repository.members(planId: planId))
        } catch {
            guard members.value == nil, let presentation = ErrorPresentation(error) else { return }
            members = .failed(presentation)
        }
    }

    private func loadDetail() async {
        if detail.value == nil { detail = .loading }
        do {
            let plan = try await repository.plan(id: planId)
            detail = .loaded(plan)
            onLoaded(plan)
        } catch {
            if [.notPlanMember, .planNotFound, .planPurged].contains(error.code) {
                detail = .failed(ErrorPresentation(
                    title: String(localized: "Plan not available"),
                    message: String(localized: "This plan was deleted, or you're no longer a member."),
                    canRetry: false))
                onUnavailable(planId)
                return
            }
            // A preloaded plan stays on screen when only the refresh failed.
            guard detail.value == nil, let presentation = ErrorPresentation(error) else { return }
            detail = .failed(presentation)
        }
    }
}
