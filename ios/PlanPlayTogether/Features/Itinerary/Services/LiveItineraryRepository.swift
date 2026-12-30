struct LiveItineraryRepository: ItineraryRepository {
    let api: APIClient

    func itinerary(planId: String) async throws(APIError) -> Itinerary {
        try await api.send(ItineraryEndpoints.itinerary(planId: planId))
    }

    func members(planId: String) async throws(APIError) -> [PlanMember] {
        try await api.send(PlanScopeEndpoints.members(planId: planId))
    }

    func event(id: String) async throws(APIError) -> EventDetail {
        try await api.send(ItineraryEndpoints.event(id: id))
    }

    func createEvent(planId: String, _ body: CreateEventBody) async throws(APIError) -> EventDetail {
        try await api.send(ItineraryEndpoints.create(planId: planId, body))
    }

    func updateEvent(id: String, _ body: UpdateEventBody) async throws(APIError) -> EventDetail {
        try await api.send(ItineraryEndpoints.update(id: id, body))
    }

    func setAttendees(eventId: String, _ choice: AttendeeChoice) async throws(APIError) -> EventDetail {
        try await api.send(ItineraryEndpoints.setAttendees(eventId: eventId, SetAttendeesBody(choice: choice)))
    }

    func setGoing(eventId: String, _ going: Bool) async throws(APIError) {
        _ = try await api.send(ItineraryEndpoints.setGoing(eventId: eventId, going))
    }

    func deleteEvent(id: String, deleteExpenses: Bool) async throws(APIError) -> EventDeletionResult {
        try await api.send(ItineraryEndpoints.delete(id: id, deleteExpenses: deleteExpenses))
    }

    func addPhoto(eventId: String, mediaId: String) async throws(APIError) -> EventPhoto {
        try await api.send(ItineraryEndpoints.addPhoto(eventId: eventId, mediaId: mediaId))
    }

    func deletePhoto(eventId: String, photoId: String) async throws(APIError) {
        _ = try await api.send(ItineraryEndpoints.deletePhoto(eventId: eventId, photoId: photoId))
    }
}
