import Foundation
import Testing
@testable import PlanPlayTogether

struct UpdateEventBodyTests {
    private static let event = ItineraryFixtures.dinnerDetail

    private func encoded(_ body: UpdateEventBody) throws -> String {
        String(decoding: try JSONCoding.encoder().encode(body), as: UTF8.self)
    }

    @Test func anUntouchedFormChangesNothing() throws {
        let body = UpdateEventBody(from: Self.event, to: EventDraft(event: Self.event))
        #expect(body.isEmpty)
        #expect(try encoded(body) == #"{"version":2}"#)
    }

    @Test func spacesAloneAreNoChange() {
        var draft = EventDraft(event: Self.event)
        draft.title += "  "
        draft.notes = "\n" + draft.notes
        #expect(UpdateEventBody(from: Self.event, to: draft).isEmpty)
    }

    @Test func movingToIdeasAndClearingSendNull() throws {
        var draft = EventDraft(event: Self.event)
        draft.dayDate = nil
        draft.startTime = nil
        draft.endTime = nil
        draft.placeName = ""
        draft.links = []

        let body = UpdateEventBody(from: Self.event, to: draft)

        #expect(try encoded(body) == #"{"dayDate":null,"endTime":null,"lat":null,"links":null,"lng":null,"placeName":null,"startTime":null,"version":2}"#)
        #expect(body.changedFields == [.dayDate, .startTime, .endTime, .placeName, .links])
    }

    @Test func onlyTheChangedFieldsAreSent() throws {
        var draft = EventDraft(event: Self.event)
        draft.dayDate = ItineraryFixtures.days[1]
        draft.startTime = ClockTime(hour: 20, minute: 0)

        #expect(try encoded(UpdateEventBody(from: Self.event, to: draft)) == #"{"dayDate":"2026-12-13","startTime":"20:00","version":2}"#)
    }

    @Test func aChangedLinkSendsTheWholeList() throws {
        var draft = EventDraft(event: Self.event)
        draft.links.append(EventLinkDraft(url: "https://example.com/b"))

        let json = try encoded(UpdateEventBody(from: Self.event, to: draft))

        #expect(json.contains(#""links":[{"label":"Menu","url":"https:\/\/www.cervejariaramiro.com"},{"url":"https:\/\/example.com\/b"}]"#))
    }

    @Test func aNewPlaceClearsTheOldCoordinates() throws {
        var draft = EventDraft(event: Self.event)
        draft.placeName = "Somewhere else"

        let json = try encoded(UpdateEventBody(from: Self.event, to: draft))

        #expect(json == #"{"lat":null,"lng":null,"placeName":"Somewhere else","version":2}"#)
    }

    @Test func otherEditsKeepTheCoordinates() throws {
        var draft = EventDraft(event: Self.event)
        draft.notes = "More"

        #expect(try encoded(UpdateEventBody(from: Self.event, to: draft)) == #"{"notes":"More","version":2}"#)
    }

    @Test func whoIsGoingIsSentAsOneOfTwoShapes() throws {
        let everyone = String(decoding: try JSONCoding.encoder().encode(SetAttendeesBody(choice: .everyone)), as: UTF8.self)
        let some = String(decoding: try JSONCoding.encoder().encode(SetAttendeesBody(choice: .only(["u-b", "u-a"]))), as: UTF8.self)
        let nobody = String(decoding: try JSONCoding.encoder().encode(SetAttendeesBody(choice: .only([]))), as: UTF8.self)
        #expect(everyone == #"{"everyone":true}"#)
        #expect(some == #"{"userIds":["u-a","u-b"]}"#)
        #expect(nobody == #"{"userIds":[]}"#)
    }
}
