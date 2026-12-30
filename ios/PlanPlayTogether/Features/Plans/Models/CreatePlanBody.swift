/// Body of `POST /plans`. Optional fields that are `nil` are left out.
struct CreatePlanBody: Encodable, Hashable, Sendable {
    let title: String
    let description: String?
    let destination: String?
    let startDate: CalendarDate
    let endDate: CalendarDate
    let currency: String
    var coverMediaId: String?
}
