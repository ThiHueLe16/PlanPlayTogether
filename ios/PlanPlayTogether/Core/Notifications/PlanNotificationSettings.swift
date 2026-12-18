/// `GET/PUT /plans/{planId}/notifications` (contract §12): whether this plan's pushes are muted for me.
struct PlanNotificationSettings: Codable, Hashable, Sendable {
    let muted: Bool
}
