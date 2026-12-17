import Foundation

/// Sample data for previews.
enum ItineraryFixtures {
    static let anna = UserSummary(id: "u-anna", handle: "anna_s", displayName: "Anna Schmidt")
    static let ben = UserSummary(id: "u-ben", handle: "ben", displayName: "Ben Okafor")
    static let maya = UserSummary(id: "u-maya", handle: "maya", displayName: "Maya Lindqvist")

    static let days = [CalendarDate("2026-12-12")!, CalendarDate("2026-12-13")!, CalendarDate("2026-12-14")!]

    static let context = PlanContext(
        planId: "p-lisbon", title: "Lisbon long weekend", currency: "EUR", startDate: days[0], endDate: days[2],
        days: days, myRole: .owner)

    static let members: [PlanMember] = [
        PlanMember(user: anna, role: .owner, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_000_000), leftAt: nil),
        PlanMember(user: ben, role: .member, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_100_000), leftAt: nil),
        PlanMember(user: maya, role: .member, status: .active, joinedAt: Date(timeIntervalSince1970: 1_790_200_000), leftAt: nil),
    ]

    static let dinner = EventSummary(
        id: "e-dinner", dayDate: days[0], startTime: ClockTime(hour: 19, minute: 30), endTime: ClockTime(hour: 22, minute: 0),
        title: "Dinner at Cervejaria Ramiro", placeName: "Cervejaria Ramiro", address: "Av. Almirante Reis 1, Lisboa",
        lat: Decimal(string: "38.720581"), lng: Decimal(string: "-9.135850"), linkCount: 1, photoCount: 2,
        expenseTotal: Money(amountMinor: 18_450, currency: "EUR"), attendeeCount: 3, everyoneGoing: true, version: 2)

    static let tram = EventSummary(
        id: "e-tram", dayDate: days[1], startTime: ClockTime(hour: 10, minute: 0), endTime: nil,
        title: "Tram 28 to Alfama", placeName: nil, address: nil, lat: nil, lng: nil, linkCount: 0, photoCount: 0,
        expenseTotal: nil, attendeeCount: 2, everyoneGoing: false, version: 1)

    static let sintra = EventSummary(
        id: "e-sintra", dayDate: nil, startTime: nil, endTime: nil, title: "Day trip to Sintra", placeName: "Sintra",
        address: nil, lat: nil, lng: nil, linkCount: 2, photoCount: 0, expenseTotal: nil, attendeeCount: 3,
        everyoneGoing: true, version: 1)

    static let itinerary = Itinerary(
        days: [
            ItineraryDay(date: days[0], events: [dinner]),
            ItineraryDay(date: days[1], events: [tram]),
            ItineraryDay(date: days[2], events: []),
        ],
        ideas: [sintra])

    static let emptyItinerary = Itinerary(days: days.map { ItineraryDay(date: $0, events: []) }, ideas: [])

    static let dinnerDetail = EventDetail(
        summary: dinner, notes: "Book for 8 people. Try the garlic prawns.",
        links: [EventLink(label: "Menu", url: URL(string: "https://www.cervejariaramiro.com")!)],
        attendees: [], createdBy: anna,
        photos: [
            EventPhoto(id: "ph-1", url: URL(string: "https://example.com/1.jpg")!, thumbUrl: nil, uploadedBy: ben,
                       createdAt: Date(timeIntervalSince1970: 1_797_000_000)),
            EventPhoto(id: "ph-2", url: URL(string: "https://example.com/2.jpg")!, thumbUrl: nil, uploadedBy: anna,
                       createdAt: Date(timeIntervalSince1970: 1_797_000_600)),
        ])

    static let tramDetail = EventDetail(
        summary: tram, notes: nil, links: [], attendees: [anna, ben], createdBy: ben, photos: [])
}
