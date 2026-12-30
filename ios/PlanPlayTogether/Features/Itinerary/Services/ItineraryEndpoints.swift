import Foundation

/// The itinerary calls (contract §7).
enum ItineraryEndpoints {
    static func itinerary(planId: String) -> Endpoint<Itinerary> {
        Endpoint(.get, "/plans/\(planId)/itinerary")
    }

    static func create(planId: String, _ body: CreateEventBody) -> Endpoint<EventDetail> {
        Endpoint(.post, "/plans/\(planId)/events", body: body)
    }

    static func event(id: String) -> Endpoint<EventDetail> {
        Endpoint(.get, "/events/\(id)")
    }

    static func update(id: String, _ body: UpdateEventBody) -> Endpoint<EventDetail> {
        Endpoint(.patch, "/events/\(id)", body: body)
    }

    static func setAttendees(eventId: String, _ body: SetAttendeesBody) -> Endpoint<EventDetail> {
        Endpoint(.put, "/events/\(eventId)/attendees", body: body)
    }

    static func setGoing(eventId: String, _ going: Bool) -> Endpoint<EmptyResponse> {
        Endpoint(going ? .post : .delete, "/events/\(eventId)/attendees/me")
    }

    static func delete(id: String, deleteExpenses: Bool) -> Endpoint<EventDeletionResult> {
        Endpoint(.delete, "/events/\(id)", query: [URLQueryItem(name: "deleteExpenses", value: String(deleteExpenses))])
    }

    static func addPhoto(eventId: String, mediaId: String) -> Endpoint<EventPhoto> {
        Endpoint(.post, "/events/\(eventId)/photos", body: AddPhotoBody(mediaId: mediaId))
    }

    static func deletePhoto(eventId: String, photoId: String) -> Endpoint<EmptyResponse> {
        Endpoint(.delete, "/events/\(eventId)/photos/\(photoId)")
    }
}
