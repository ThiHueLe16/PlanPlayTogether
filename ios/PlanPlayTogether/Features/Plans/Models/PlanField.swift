/// The create-plan fields, named as the server's `fieldErrors` name them.
enum PlanField: String, Hashable, Sendable, CaseIterable {
    case title
    case destination
    case description
    case startDate
    case endDate
    case currency
    case coverMediaId
}
