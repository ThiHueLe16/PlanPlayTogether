import Foundation
import Testing
@testable import PlanPlayTogether

/// The itinerary calls against contract §7.
struct ItineraryWireFormatTests {
    private static let baseURL = URL(string: "http://localhost:8080/api/v1")!
    private static let tokens = AuthTokens(accessToken: "a", refreshToken: "r", accessTokenExpiresAt: .distantFuture)
    private static let user = #"{"id":"u-1","handle":"anna_s","displayName":"Anna","isFormerMember":false}"#
    private static let summary = #""id":"e-1","dayDate":"2026-12-12","startTime":"19:30","endTime":"22:00","title":"Dinner","placeName":"Ramiro","lat":38.720581,"lng":-9.13585,"linkCount":1,"photoCount":1,"expenseTotal":{"amountMinor":18450,"currency":"EUR"},"attendeeCount":2,"everyoneGoing":false,"version":3"#
    private static let detail = #"{\#(summary),"notes":"Book","links":[{"label":"Menu","url":"https://example.com/menu"},{"url":"https://example.com/b"}],"attendees":[\#(user),{"id":"u-2","isFormerMember":true}],"createdBy":\#(user),"photos":[{"id":"ph-1","url":"https://s3/1","uploadedBy":\#(user),"createdAt":"2026-12-12T20:00:00Z"}]}"#
    private static let idea = #"{"id":"e-2","title":"Sintra","linkCount":0,"photoCount":0,"attendeeCount":3,"everyoneGoing":true,"version":1}"#

    private func repository(_ transport: ScriptedTransport) -> LiveItineraryRepository {
        let session = AuthSession(store: InMemoryTokenStore(Self.tokens), baseURL: Self.baseURL, transport: transport)
        return LiveItineraryRepository(api: APIClient(baseURL: Self.baseURL, transport: transport, session: session))
    }

    @Test func decodesTheItineraryWithEmptyDaysAndIdeas() async throws {
        let transport = ScriptedTransport {
            ScriptedTransport.reply(200, #"{"days":[{"date":"2026-12-12","events":[{\#(Self.summary)}]},{"date":"2026-12-13","events":[]}],"ideas":[\#(Self.idea)]}"#, for: $0)
        }

        let itinerary = try await repository(transport).itinerary(planId: "p-1")

        #expect(itinerary.days.map(\.date.description) == ["2026-12-12", "2026-12-13"])
        let dinner = try #require(itinerary.days.first?.events.first)
        #expect(dinner.startTime == ClockTime(hour: 19, minute: 30))
        #expect(dinner.lat == Decimal(string: "38.720581"))
        #expect(dinner.expenseTotal == Money(amountMinor: 18450, currency: "EUR"))
        let idea = try #require(itinerary.ideas.first)
        #expect(idea.dayDate == nil)
        #expect(idea.startTime == nil)
        #expect(idea.expenseTotal == nil)
        #expect(idea.mapsURL == nil)
        #expect(transport.requests.first?.url?.path() == "/api/v1/plans/p-1/itinerary")
    }

    @Test func decodesAFlatEventDetail() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(200, Self.detail, for: $0) }

        let event = try await repository(transport).event(id: "e-1")

        #expect(event.summary.title == "Dinner")
        #expect(event.summary.version == 3)
        #expect(event.links.map(\.label) == ["Menu", nil])
        #expect(event.attendees.last?.isFormerMember == true)
        #expect(event.photos.first?.thumbUrl == nil)
        #expect(event.isGoing("u-1"))
        #expect(!event.isGoing("u-3"))
        let maps = try #require(event.summary.mapsURL?.absoluteString)
        #expect(maps.contains("ll=38.720581,-9.13585"))
    }

    @Test func aDetailWithoutOptionalListsStillDecodes() async throws {
        let transport = ScriptedTransport {
            ScriptedTransport.reply(200, #"{"id":"e-2","title":"Sintra","linkCount":0,"photoCount":0,"attendeeCount":3,"everyoneGoing":true,"version":1,"createdBy":\#(Self.user)}"#, for: $0)
        }

        let event = try await repository(transport).event(id: "e-2")

        #expect(event.links.isEmpty)
        #expect(event.attendees.isEmpty)
        #expect(event.photos.isEmpty)
        #expect(event.isGoing("anyone"))
    }

    @Test func theCallsUseTheContractsPaths() async throws {
        let transport = ScriptedTransport { request in
            switch (request.httpMethod!, request.url!.path()) {
            case ("DELETE", "/api/v1/events/e-1"):
                ScriptedTransport.reply(200, #"{"movedExpenseCount":1,"deletedExpenseCount":2,"deletedPhotoCount":3}"#, for: request)
            case ("POST", "/api/v1/events/e-1/photos"):
                ScriptedTransport.reply(201, #"{"id":"ph-9","url":"https://s3/9","uploadedBy":\#(Self.user),"createdAt":"2026-12-12T20:00:00Z"}"#, for: request)
            case ("POST", "/api/v1/events/e-1/attendees/me"), ("DELETE", "/api/v1/events/e-1/attendees/me"),
                 ("DELETE", "/api/v1/events/e-1/photos/ph-1"):
                ScriptedTransport.reply(204, for: request)
            default:
                ScriptedTransport.reply(200, Self.detail, for: request)
            }
        }
        let repository = repository(transport)
        let body = try #require({ () -> CreateEventBody? in
            var draft = EventDraft(dayDate: nil)
            draft.title = "Sintra"
            return draft.createBody(planDays: [])
        }())

        _ = try await repository.createEvent(planId: "p-1", body)
        _ = try await repository.updateEvent(id: "e-1", UpdateEventBody(version: 3))
        _ = try await repository.setAttendees(eventId: "e-1", .everyone)
        try await repository.setGoing(eventId: "e-1", true)
        try await repository.setGoing(eventId: "e-1", false)
        let deletion = try await repository.deleteEvent(id: "e-1", deleteExpenses: true)
        let photo = try await repository.addPhoto(eventId: "e-1", mediaId: "m-1")
        try await repository.deletePhoto(eventId: "e-1", photoId: "ph-1")

        #expect(deletion == EventDeletionResult(movedExpenseCount: 1, deletedExpenseCount: 2, deletedPhotoCount: 3))
        #expect(photo.id == "ph-9")
        let requests = transport.requests
        #expect(requests.map { "\($0.httpMethod!) \($0.url!.path())" } == [
            "POST /api/v1/plans/p-1/events",
            "PATCH /api/v1/events/e-1",
            "PUT /api/v1/events/e-1/attendees",
            "POST /api/v1/events/e-1/attendees/me",
            "DELETE /api/v1/events/e-1/attendees/me",
            "DELETE /api/v1/events/e-1",
            "POST /api/v1/events/e-1/photos",
            "DELETE /api/v1/events/e-1/photos/ph-1",
        ])
        #expect(requests[0].httpBody.map { String(decoding: $0, as: UTF8.self) } == #"{"title":"Sintra"}"#)
        #expect(requests[5].url?.query() == "deleteExpenses=true")
        #expect(requests[6].httpBody.map { String(decoding: $0, as: UTF8.self) } == #"{"mediaId":"m-1"}"#)
    }
}
