/// What a plan's sections (itinerary, chat, expenses) need to know about the plan they belong to.
struct PlanContext: Hashable, Sendable {
    let planId: String
    let title: String
    /// Balances and converted amounts are in this currency.
    let currency: String
    let startDate: CalendarDate
    let endDate: CalendarDate
    /// Every day from start to end.
    let days: [CalendarDate]
    let myRole: PlanRole

    var isOwner: Bool { myRole == .owner }
}
