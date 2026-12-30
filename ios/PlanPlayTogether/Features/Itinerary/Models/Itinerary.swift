/// `GET /plans/{planId}/itinerary`: every plan day (also empty ones), then the Ideas not on a day yet.
struct Itinerary: Decodable, Hashable, Sendable {
    let days: [ItineraryDay]
    let ideas: [EventSummary]

}
