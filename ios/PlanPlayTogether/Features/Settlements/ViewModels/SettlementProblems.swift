import Foundation

/// What the payment screens say about failures every one of them can meet.
enum SettlementProblems {
    /// The plan is gone, or I'm no longer in it: nothing here can be retried.
    static func isUnavailable(_ error: APIError) -> Bool {
        [.notPlanMember, .planNotFound, .planPurged].contains(error.code)
    }

    static let unavailable = ErrorPresentation(
        title: String(localized: "Plan not available"),
        message: String(localized: "This plan was deleted, or you're no longer a member."),
        canRetry: false)
}
