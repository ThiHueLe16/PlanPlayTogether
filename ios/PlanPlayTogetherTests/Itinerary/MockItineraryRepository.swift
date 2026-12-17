import Foundation
import os
@testable import PlanPlayTogether

/// Every call succeeds with fixtures unless a handler says otherwise; records what was sent.
final class MockItineraryRepository: ItineraryRepository {
    typealias ItineraryHandler = @Sendable () async throws(APIError) -> Itinerary
    typealias MembersHandler = @Sendable () async throws(APIError) -> [PlanMember]
    typealias EventHandler = @Sendable (String) async throws(APIError) -> EventDetail
    typealias CreateHandler = @Sendable (CreateEventBody) async throws(APIError) -> EventDetail
    typealias UpdateHandler = @Sendable (UpdateEventBody) async throws(APIError) -> EventDetail
    typealias AttendeesHandler = @Sendable (AttendeeChoice) async throws(APIError) -> EventDetail
    typealias GoingHandler = @Sendable (Bool) async throws(APIError) -> Void
    typealias DeleteHandler = @Sendable (Bool) async throws(APIError) -> EventDeletionResult
    typealias AddPhotoHandler = @Sendable (String) async throws(APIError) -> EventPhoto
    typealias DeletePhotoHandler = @Sendable (String) async throws(APIError) -> Void

    static let deletion = EventDeletionResult(movedExpenseCount: 2, deletedExpenseCount: 0, deletedPhotoCount: 2)

    struct Log: Sendable {
        var itineraryLoads = 0
        var memberLoads = 0
        var eventLoads = 0
        var created: [CreateEventBody] = []
        var updates: [UpdateEventBody] = []
        var attendees: [AttendeeChoice] = []
        var going: [Bool] = []
        var deletes: [Bool] = []
        var addedMediaIds: [String] = []
        var deletedPhotoIds: [String] = []
    }

    private let onItinerary: ItineraryHandler
    private let onMembers: MembersHandler
    private let onEvent: EventHandler
    private let onCreate: CreateHandler
    private let onUpdate: UpdateHandler
    private let onAttendees: AttendeesHandler
    private let onGoing: GoingHandler
    private let onDelete: DeleteHandler
    private let onAddPhoto: AddPhotoHandler
    private let onDeletePhoto: DeletePhotoHandler
    private let log = OSAllocatedUnfairLock(initialState: Log())

    init(
        onItinerary: @escaping ItineraryHandler = { () throws(APIError) in ItineraryFixtures.itinerary },
        onMembers: @escaping MembersHandler = { () throws(APIError) in ItineraryFixtures.members },
        onEvent: @escaping EventHandler = { _ throws(APIError) in ItineraryFixtures.dinnerDetail },
        onCreate: @escaping CreateHandler = { _ throws(APIError) in ItineraryFixtures.dinnerDetail },
        onUpdate: @escaping UpdateHandler = { _ throws(APIError) in ItineraryFixtures.dinnerDetail },
        onAttendees: @escaping AttendeesHandler = { _ throws(APIError) in ItineraryFixtures.tramDetail },
        onGoing: @escaping GoingHandler = { _ throws(APIError) in },
        onDelete: @escaping DeleteHandler = { _ throws(APIError) in MockItineraryRepository.deletion },
        onAddPhoto: @escaping AddPhotoHandler = { _ throws(APIError) in ItineraryFixtures.dinnerDetail.photos[0] },
        onDeletePhoto: @escaping DeletePhotoHandler = { _ throws(APIError) in }
    ) {
        self.onItinerary = onItinerary
        self.onMembers = onMembers
        self.onEvent = onEvent
        self.onCreate = onCreate
        self.onUpdate = onUpdate
        self.onAttendees = onAttendees
        self.onGoing = onGoing
        self.onDelete = onDelete
        self.onAddPhoto = onAddPhoto
        self.onDeletePhoto = onDeletePhoto
    }

    var calls: Log { log.withLock { $0 } }

    func itinerary(planId: String) async throws(APIError) -> Itinerary {
        log.withLock { $0.itineraryLoads += 1 }
        return try await onItinerary()
    }

    func members(planId: String) async throws(APIError) -> [PlanMember] {
        log.withLock { $0.memberLoads += 1 }
        return try await onMembers()
    }

    func event(id: String) async throws(APIError) -> EventDetail {
        log.withLock { $0.eventLoads += 1 }
        return try await onEvent(id)
    }

    func createEvent(planId: String, _ body: CreateEventBody) async throws(APIError) -> EventDetail {
        log.withLock { $0.created.append(body) }
        return try await onCreate(body)
    }

    func updateEvent(id: String, _ body: UpdateEventBody) async throws(APIError) -> EventDetail {
        log.withLock { $0.updates.append(body) }
        return try await onUpdate(body)
    }

    func setAttendees(eventId: String, _ choice: AttendeeChoice) async throws(APIError) -> EventDetail {
        log.withLock { $0.attendees.append(choice) }
        return try await onAttendees(choice)
    }

    func setGoing(eventId: String, _ going: Bool) async throws(APIError) {
        log.withLock { $0.going.append(going) }
        try await onGoing(going)
    }

    func deleteEvent(id: String, deleteExpenses: Bool) async throws(APIError) -> EventDeletionResult {
        log.withLock { $0.deletes.append(deleteExpenses) }
        return try await onDelete(deleteExpenses)
    }

    func addPhoto(eventId: String, mediaId: String) async throws(APIError) -> EventPhoto {
        log.withLock { $0.addedMediaIds.append(mediaId) }
        return try await onAddPhoto(mediaId)
    }

    func deletePhoto(eventId: String, photoId: String) async throws(APIError) {
        log.withLock { $0.deletedPhotoIds.append(photoId) }
        try await onDeletePhoto(photoId)
    }
}
