import Foundation
import Observation

/// "Recently deleted": plans I deleted, restorable until their purge date.
@MainActor
@Observable
final class DeletedPlansViewModel {
    private(set) var state: AsyncState<[DeletedPlan]> = .idle
    /// The plan being restored; one at a time.
    private(set) var restoringId: String?
    /// A refused restore or a failed refresh (alert).
    var problem: String?
    private(set) var problemTitle = ""

    @ObservationIgnored private let settings: any PlanSettingsRepository
    @ObservationIgnored private let onRestored: @MainActor (PlanDetail) async -> Void

    init(settings: any PlanSettingsRepository, onRestored: @escaping @MainActor (PlanDetail) async -> Void) {
        self.settings = settings
        self.onRestored = onRestored
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            state = .loaded(try await settings.deletedPlans())
        } catch {
            guard let presentation = ErrorPresentation(error) else { return }
            if state.value == nil {
                state = .failed(presentation)
            } else {
                show(String(localized: "Couldn't refresh"), presentation.message)
            }
        }
    }

    func restore(_ plan: DeletedPlan) async {
        guard restoringId == nil else { return }
        restoringId = plan.id
        defer { restoringId = nil }
        do {
            let restored = try await settings.restorePlan(id: plan.id)
            drop(plan.id)
            await onRestored(restored)
        } catch {
            switch error.code {
            case .planPurged:
                drop(plan.id)
                show(String(localized: "Couldn't restore"), String(localized: "\u{201C}\(plan.title)\u{201D} was deleted for good and can't be restored."))
            case .planNotFound:
                drop(plan.id)
                show(String(localized: "Couldn't restore"),
                     String(localized: "\u{201C}\(plan.title)\u{201D} can't be restored any more."))
            default:
                if let presentation = ErrorPresentation(error) {
                    show(String(localized: "Couldn't restore"), presentation.message)
                }
            }
        }
    }

    private func show(_ title: String, _ message: String) {
        problemTitle = title
        problem = message
    }

    private func drop(_ id: String) {
        guard let plans = state.value else { return }
        state = .loaded(plans.filter { $0.id != id })
    }
}
