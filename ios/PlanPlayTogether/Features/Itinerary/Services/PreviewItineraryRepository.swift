/// For previews: fixed events, every change succeeds.
struct PreviewItineraryRepository: ItineraryRepository {
    var itinerary = ItineraryFixtures.itinerary

    func itinerary(planId: String) async throws(APIError) -> Itinerary { itinerary }

    func members(planId: String) async throws(APIError) -> [PlanMember] { ItineraryFixtures.members }

    func event(id: String) async throws(APIError) -> EventDetail {
        id == ItineraryFixtures.tram.id ? ItineraryFixtures.tramDetail : ItineraryFixtures.dinnerDetail
    }

    func createEvent(planId: String, _ body: CreateEventBody) async throws(APIError) -> EventDetail {
        ItineraryFixtures.dinnerDetail
    }

    func updateEvent(id: String, _ body: UpdateEventBody) async throws(APIError) -> EventDetail {
        ItineraryFixtures.dinnerDetail
    }

    func setAttendees(eventId: String, _ choice: AttendeeChoice) async throws(APIError) -> EventDetail {
        ItineraryFixtures.tramDetail
    }

    func setGoing(eventId: String, _ going: Bool) async throws(APIError) {}

    func deleteEvent(id: String, deleteExpenses: Bool) async throws(APIError) -> EventDeletionResult {
        EventDeletionResult(movedExpenseCount: 1, deletedExpenseCount: 0, deletedPhotoCount: 2)
    }

    func addPhoto(eventId: String, mediaId: String) async throws(APIError) -> EventPhoto {
        ItineraryFixtures.dinnerDetail.photos[0]
    }

    func deletePhoto(eventId: String, photoId: String) async throws(APIError) {}
}
