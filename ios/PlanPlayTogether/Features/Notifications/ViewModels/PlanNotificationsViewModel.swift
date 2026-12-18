import Observation

/// A plan's mute switch: no pushes from this plan for me (the in-app badges stay).
@MainActor
@Observable
final class PlanNotificationsViewModel {
    /// Whether the plan is muted.
    private(set) var state: AsyncState<Bool> = .idle
    private(set) var isSaving = false
    /// A change that didn't save (alert); the switch is back where it was.
    var problem: String?

    let planId: String
    @ObservationIgnored private let repository: any NotificationsRepository

    init(planId: String, repository: any NotificationsRepository) {
        self.planId = planId
        self.repository = repository
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let settings = try await repository.planSettings(planId: planId)
            // A change being saved wins over what was read before it.
            guard !isSaving else { return }
            state = .loaded(settings.muted)
        } catch {
            guard let presentation = ErrorPresentation(error), state.value == nil else { return }
            state = .failed(presentation)
        }
    }

    /// Shown at once; put back if the server refuses.
    func setMuted(_ muted: Bool) async {
        guard let current = state.value, current != muted, !isSaving else { return }
        isSaving = true
        state = .loaded(muted)
        defer { isSaving = false }
        do {
            state = .loaded(try await repository.setMuted(planId: planId, muted: muted).muted)
        } catch {
            state = .loaded(current)
            problem = ErrorPresentation(error)?.message
        }
    }
}
