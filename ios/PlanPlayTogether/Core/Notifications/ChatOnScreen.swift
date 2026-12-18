import Observation

/// Which plan's chat is on screen right now: its new messages show no banner (the chat shows them already).
@MainActor
@Observable
final class ChatOnScreen {
    private(set) var planId: String?

    func shows(planId: String) {
        self.planId = planId
    }

    /// Only the chat that is leaving clears it: a chat opened over another one (via a notification) keeps its claim.
    func hides(planId: String) {
        if self.planId == planId { self.planId = nil }
    }

    /// Whether a notification would only repeat what the screen shows.
    func covers(_ target: NotificationTarget) -> Bool {
        target.kind == .chat && target.planId == planId
    }
}
