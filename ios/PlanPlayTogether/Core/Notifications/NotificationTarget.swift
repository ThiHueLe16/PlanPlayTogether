/// Where a tapped notification leads: a plan, and what in it (contract §12, the payload's `planId` and `target`).
struct NotificationTarget: Hashable, Sendable {
    enum Kind: String, Sendable {
        case chat = "CHAT"
        case event = "EVENT"
        case expense = "EXPENSE"
        case settlement = "SETTLEMENT"
        /// The plan screen itself (someone joined, something was removed, the plan was deleted).
        case plan = "PLAN"
    }

    let planId: String
    let kind: Kind
    /// The event or expense, for `.event` and `.expense`; the payment for `.settlement`.
    let id: String?

    init(planId: String, kind: Kind, id: String? = nil) {
        self.planId = planId
        self.kind = kind
        self.id = id
    }

    /// Read from a notification's payload; `nil` when it isn't one of ours. An unknown target type (a newer
    /// server) still opens the plan.
    init?(userInfo: [AnyHashable: Any]) {
        guard let planId = userInfo["planId"] as? String, !planId.isEmpty else { return nil }
        let target = userInfo["target"] as? [String: Any]
        let kind = (target?["type"] as? String).flatMap(Kind.init(rawValue:)) ?? .plan
        let id = (target?["id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        // An event or expense without its id can only open the plan.
        if (kind == .event || kind == .expense) && id == nil {
            self.init(planId: planId, kind: .plan)
        } else {
            self.init(planId: planId, kind: kind, id: id)
        }
    }

    #if DEBUG
    /// `planId:KIND[:id]`, from the `-open-notification` launch argument (UI tests: a tap without a real push).
    init?(launchArgument: String) {
        let parts = launchArgument.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2, !parts[0].isEmpty, let kind = Kind(rawValue: parts[1]) else { return nil }
        self.init(planId: parts[0], kind: kind, id: parts.count > 2 && !parts[2].isEmpty ? parts[2] : nil)
    }
    #endif
}
