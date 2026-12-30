import Foundation
@testable import PlanPlayTogether

/// Events and contexts for the itinerary tests.
enum ItineraryTestData {
    static func context(myRole: PlanRole = .owner) -> PlanContext {
        let base = ItineraryFixtures.context
        return PlanContext(
            planId: base.planId, title: base.title, currency: base.currency, startDate: base.startDate,
            endDate: base.endDate, days: base.days, myRole: myRole)
    }

    /// `ItineraryFixtures.dinnerDetail` with some fields changed.
    static func dinner(
        title: String = ItineraryFixtures.dinner.title,
        dayDate: CalendarDate? = ItineraryFixtures.dinner.dayDate,
        placeName: String? = ItineraryFixtures.dinner.placeName,
        notes: String? = ItineraryFixtures.dinnerDetail.notes,
        links: [EventLink] = ItineraryFixtures.dinnerDetail.links,
        everyoneGoing: Bool = true,
        attendees: [UserSummary] = [],
        createdBy: UserSummary = ItineraryFixtures.anna,
        photos: [EventPhoto] = ItineraryFixtures.dinnerDetail.photos,
        version: Int = 2
    ) -> EventDetail {
        let base = ItineraryFixtures.dinner
        let summary = EventSummary(
            id: base.id, dayDate: dayDate, startTime: base.startTime, endTime: base.endTime, title: title,
            placeName: placeName, address: base.address, lat: base.lat, lng: base.lng, linkCount: links.count,
            photoCount: photos.count, expenseTotal: base.expenseTotal, attendeeCount: base.attendeeCount,
            everyoneGoing: everyoneGoing, version: version)
        return EventDetail(
            summary: summary, notes: notes, links: links, attendees: attendees, createdBy: createdBy, photos: photos)
    }
}

/// A fixed signed-in user, or one that can't be told.
struct MockCurrentUser: CurrentUserProvider {
    var id: String? = ItineraryFixtures.anna.id

    func userId() async throws(APIError) -> String {
        guard let id else { throw .transport(.timedOut) }
        return id
    }
}
