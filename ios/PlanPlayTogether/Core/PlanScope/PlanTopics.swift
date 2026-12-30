/// A plan's STOMP destinations (contract §10). The plan id is lower-cased: the broker matches destinations exactly
/// and the server uses the lower-case UUID.
enum PlanTopics {
    /// Chat messages as they are sent (`ChatMessage`).
    static func messages(planId: String) -> String {
        "/topic/plans/\(planId.lowercased())/messages"
    }

    /// Change signals (`PlanActivity`), including who is typing.
    static func activity(planId: String) -> String {
        "/topic/plans/\(planId.lowercased())/activity"
    }

    /// Where a chat message is sent.
    static func sendMessage(planId: String) -> String {
        "/app/plans/\(planId.lowercased())/messages"
    }

    /// Where "I'm typing" is sent.
    static func typing(planId: String) -> String {
        "/app/plans/\(planId.lowercased())/typing"
    }
}
