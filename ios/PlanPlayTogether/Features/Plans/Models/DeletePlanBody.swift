/// Body of `DELETE /plans/{planId}`: the title, typed by the owner, as the confirmation.
struct DeletePlanBody: Encodable, Hashable, Sendable {
    let confirmTitle: String
}
