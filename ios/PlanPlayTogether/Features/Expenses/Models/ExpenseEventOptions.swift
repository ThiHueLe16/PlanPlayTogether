/// The plan's events as the expense form offers them: `GET /plans/{id}/itinerary` read for ids and titles only
/// (days in order, then ideas).
struct ExpenseEventOptions: Decodable, Hashable, Sendable {
    private struct Day: Decodable {
        let events: [ExpenseEventOption]
    }

    let events: [ExpenseEventOption]

    private enum CodingKeys: String, CodingKey {
        case days, ideas
    }

    init(events: [ExpenseEventOption]) {
        self.events = events
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let days = try container.decodeIfPresent([Day].self, forKey: .days) ?? []
        let ideas = try container.decodeIfPresent([ExpenseEventOption].self, forKey: .ideas) ?? []
        events = days.flatMap(\.events) + ideas
    }
}
