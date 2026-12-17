/// Plan calls that more than one feature makes (contract §6).
enum PlanScopeEndpoints {
    /// The plan's ACTIVE members.
    static func members(planId: String) -> Endpoint<[PlanMember]> {
        Endpoint(.get, "/plans/\(planId)/members")
    }
}
