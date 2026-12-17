import Foundation

/// A signal on `/topic/plans/{planId}/activity` (contract §10): something in the plan changed, refetch it. It
/// carries no data itself, and signals may arrive in any order.
struct PlanActivity: Decodable, Hashable, Sendable {
    let type: PlanActivityType
    /// The changed entity, when there is one (an event, an expense …).
    let entityId: String?
    let actor: UserSummary?

    init(type: PlanActivityType, entityId: String? = nil, actor: UserSummary? = nil) {
        self.type = type
        self.entityId = entityId
        self.actor = actor
    }

    /// A MESSAGE body of the activity topic, or `nil` when it can't be read.
    static func decode(_ data: Data) -> PlanActivity? {
        try? JSONCoding.decoder().decode(PlanActivity.self, from: data)
    }
}
