/// A plan's itinerary: its events, who goes, their photos.
protocol ItineraryRepository: Sendable {
    func itinerary(planId: String) async throws(APIError) -> Itinerary

    /// The plan's ACTIVE members (to choose who's going).
    func members(planId: String) async throws(APIError) -> [PlanMember]

    func event(id: String) async throws(APIError) -> EventDetail

    func createEvent(planId: String, _ body: CreateEventBody) async throws(APIError) -> EventDetail

    /// `409 VERSION_CONFLICT` when the event changed since `body.version`.
    func updateEvent(id: String, _ body: UpdateEventBody) async throws(APIError) -> EventDetail

    func setAttendees(eventId: String, _ choice: AttendeeChoice) async throws(APIError) -> EventDetail

    /// "I'm going" / "not going".
    func setGoing(eventId: String, _ going: Bool) async throws(APIError)

    /// The event creator or the plan's owner. `deleteExpenses`: delete the event's expenses I may delete instead of
    /// moving them to plan level.
    func deleteEvent(id: String, deleteExpenses: Bool) async throws(APIError) -> EventDeletionResult

    /// Attaches a READY `EVENT_PHOTO` upload of mine.
    func addPhoto(eventId: String, mediaId: String) async throws(APIError) -> EventPhoto

    /// The uploader or the plan's owner.
    func deletePhoto(eventId: String, photoId: String) async throws(APIError)
}
