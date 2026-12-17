/// What an activity signal is about (contract §10). A struct so a type added on the server later still decodes.
struct PlanActivityType: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let eventChanged = PlanActivityType(rawValue: "EVENT_CHANGED")
    static let expenseChanged = PlanActivityType(rawValue: "EXPENSE_CHANGED")
    static let balancesChanged = PlanActivityType(rawValue: "BALANCES_CHANGED")
    static let settlementChanged = PlanActivityType(rawValue: "SETTLEMENT_CHANGED")
    static let memberChanged = PlanActivityType(rawValue: "MEMBER_CHANGED")
    static let planDeleted = PlanActivityType(rawValue: "PLAN_DELETED")
    static let typing = PlanActivityType(rawValue: "TYPING")
}
