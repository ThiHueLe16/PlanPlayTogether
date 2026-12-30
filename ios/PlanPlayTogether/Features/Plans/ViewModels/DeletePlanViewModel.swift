import Foundation
import Observation

/// Deleting a plan: what it takes with it, then the owner types the title to confirm (contract §6).
@MainActor
@Observable
final class DeletePlanViewModel {
    let plan: PlanDetail
    private(set) var preview: AsyncState<DeletionPreview> = .idle
    var confirmText = "" {
        didSet { if confirmText != oldValue { deleteProblem = nil } }
    }
    private(set) var isDeleting = false
    private(set) var deleteProblem: String?

    @ObservationIgnored private let settings: any PlanSettingsRepository
    /// With the restore deadline, or `nil` when an earlier try's answer was lost.
    @ObservationIgnored private let onDeleted: @MainActor (Date?) -> Void

    init(
        plan: PlanDetail,
        settings: any PlanSettingsRepository,
        onDeleted: @escaping @MainActor (Date?) -> Void
    ) {
        self.plan = plan
        self.settings = settings
        self.onDeleted = onDeleted
    }

    /// The spaces the server strips (Java's `String.strip`): whitespace, but not the no-break spaces.
    private static let strippedSpaces = CharacterSet.whitespacesAndNewlines
        .subtracting(CharacterSet(charactersIn: "\u{00A0}\u{2007}\u{202F}"))

    /// What is sent: the typed text without surrounding spaces.
    var typedTitle: String { confirmText.trimmingCharacters(in: Self.strippedSpaces) }

    /// The typed title matches as the server checks it: case-sensitive and scalar by scalar (no Unicode
    /// equivalence: a differently composed "é" is a different title), surrounding spaces ignored.
    var titleMatches: Bool {
        Array(typedTitle.unicodeScalars) == Array(plan.title.unicodeScalars)
    }

    var canDelete: Bool { titleMatches && !isDeleting && preview.value != nil }

    func loadPreview() async {
        if preview.value == nil { preview = .loading }
        do {
            preview = .loaded(try await settings.deletionPreview(planId: plan.id))
        } catch {
            guard preview.value == nil, let presentation = ErrorPresentation(error) else { return }
            preview = .failed(presentation)
        }
    }

    func delete() async {
        guard canDelete else { return }
        isDeleting = true
        defer { isDeleting = false }
        deleteProblem = nil
        do {
            let result = try await settings.deletePlan(id: plan.id, confirmTitle: typedTitle)
            onDeleted(result.purgeAfter)
        } catch where [.planNotFound, .notPlanMember].contains(error.code) {
            // An earlier try went through and its answer was lost: the plan is gone.
            onDeleted(nil)
        } catch {
            deleteProblem = switch error.code {
            case .confirmationMismatch:
                String(localized: "The title doesn't match. Someone may have renamed the plan: go back and open it again.")
            case .forbidden:
                String(localized: "Only the plan's owner can delete it.")
            default:
                ErrorPresentation(error)?.message
            }
        }
    }
}
