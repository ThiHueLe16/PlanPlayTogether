import Foundation
import Observation

/// Joining a plan: a code typed in, or an opened invite link → what the plan is → join.
@MainActor
@Observable
final class JoinPlanViewModel {
    enum Phase: Hashable, Sendable {
        case entering
        case lookingUp
        case found(InvitePreview)
        case joining(InvitePreview)
    }

    var input = "" {
        didSet { if input != oldValue { problem = nil } }
    }
    private(set) var phase: Phase = .entering
    private(set) var problem: String?

    @ObservationIgnored private var reference: InviteReference?
    @ObservationIgnored private let repository: any InvitesRepository
    @ObservationIgnored private let onJoined: @MainActor (PlanDetail) async -> Void

    init(
        repository: any InvitesRepository,
        reference: InviteReference? = nil,
        onJoined: @escaping @MainActor (PlanDetail) async -> Void
    ) {
        self.repository = repository
        self.reference = reference
        self.onJoined = onJoined
    }

    /// Opened from a link: look it up right away.
    var startsWithLink: Bool { reference != nil }

    var canLookUp: Bool {
        phase == .entering && InviteReference(text: input) != nil
    }

    func lookUp() async {
        guard phase == .entering else { return }
        guard let reference = reference ?? InviteReference(text: input) else {
            problem = String(localized: "Enter the 8-character code or paste the invite link.")
            return
        }
        self.reference = reference
        phase = .lookingUp
        do {
            phase = .found(try await repository.preview(reference))
            problem = nil
        } catch {
            phase = .entering
            self.reference = nil
            problem = Self.message(for: error)
        }
    }

    func join() async {
        guard case .found(let preview) = phase, let reference else { return }
        phase = .joining(preview)
        do {
            let plan = try await repository.accept(reference)
            phase = .found(preview)
            await onJoined(plan)
        } catch {
            phase = .found(preview)
            problem = Self.message(for: error)
        }
    }

    /// Back to typing a code (after a preview of the wrong plan, or a failed link).
    func startOver() {
        guard phase != .lookingUp else { return }
        if case .joining = phase { return }
        reference = nil
        phase = .entering
    }

    private static func message(for error: APIError) -> String? {
        switch error.code {
        case .inviteNotFound?:
            return String(localized: "No plan found for this code or link. Check it, or ask for a new invite.")
        case .inviteExpired?:
            return String(localized: "This invite has expired. Ask for a new one.")
        case .inviteRevoked?:
            return String(localized: "This invite was withdrawn. Ask for a new one.")
        case .inviteNotValidForUser?:
            return String(localized: "You were removed from this plan. Ask a member for a new invite.")
        case .rateLimited?:
            let wait = error.serverError?.retryAfterSeconds.map(WaitTime.text(seconds:)) ?? String(localized: "a while")
            return String(localized: "Too many codes tried. Try again in \(wait).")
        default:
            return ErrorPresentation(error)?.message
        }
    }
}
