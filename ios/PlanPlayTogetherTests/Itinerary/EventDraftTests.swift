import Foundation
import Testing
@testable import PlanPlayTogether

struct EventDraftTests {
    private static let days = ItineraryFixtures.days

    private func draft(_ edit: (inout EventDraft) -> Void) -> EventDraft {
        var draft = EventDraft(dayDate: Self.days[0])
        draft.title = "Dinner"
        edit(&draft)
        return draft
    }

    @Test func aTitledEventIsFine() {
        #expect(draft { _ in }.problems(planDays: Self.days).isEmpty)
    }

    @Test func needsATitleOfUpTo120Characters() {
        #expect(draft { $0.title = "   " }.problems(planDays: Self.days)[.title] != nil)
        #expect(draft { $0.title = String(repeating: "é", count: 120) }.problems(planDays: Self.days).isEmpty)
        #expect(draft { $0.title = String(repeating: "é", count: 121) }.problems(planDays: Self.days)[.title] != nil)
    }

    @Test func aTitleIsOneLine() {
        #expect(draft { $0.title = "Dinner\nand drinks" }.problems(planDays: Self.days)[.title] != nil)
    }

    @Test func theURLLimitCountsWhatIsSent() {
        // 2000 "é" are 2000 characters typed but 12000 once percent-encoded.
        #expect(EventDraft.validURL("https://example.com/" + String(repeating: "é", count: 2000)) == nil)
        #expect(EventDraft.validURL("https://example.com/" + String(repeating: "a", count: 2000)) != nil)
    }

    @Test func anEditedEventKeepsItsDayEvenIfThePlansDaysLookOlder() {
        let laterDay = CalendarDate("2026-12-16")!
        #expect(draft { $0.dayDate = laterDay }.problems(planDays: Self.days, keptDay: laterDay).isEmpty)
        #expect(draft { $0.dayDate = laterDay }.problems(planDays: Self.days)[.dayDate] != nil)
    }

    @Test func aDayMustBeOneOfThePlansOrIdeas() {
        #expect(draft { $0.dayDate = nil }.problems(planDays: Self.days).isEmpty)
        #expect(draft { $0.dayDate = CalendarDate("2026-12-20") }.problems(planDays: Self.days)[.dayDate] != nil)
    }

    @Test func anEndTimeNeedsAnEarlierStart() {
        let noStart = draft { $0.endTime = ClockTime(hour: 10, minute: 0) }
        #expect(noStart.problems(planDays: Self.days)[.endTime] != nil)
        let backwards = draft {
            $0.startTime = ClockTime(hour: 10, minute: 0)
            $0.endTime = ClockTime(hour: 10, minute: 0)
        }
        #expect(backwards.problems(planDays: Self.days)[.endTime] != nil)
        let fine = draft {
            $0.startTime = ClockTime(hour: 10, minute: 0)
            $0.endTime = ClockTime(hour: 10, minute: 1)
        }
        #expect(fine.problems(planDays: Self.days).isEmpty)
    }

    @Test func thePlaceIsOneLineAndTextsHaveLimits() {
        let problems = draft {
            $0.placeName = "Bar\nRestaurant"
            $0.address = String(repeating: "a", count: 301)
            $0.notes = String(repeating: "n", count: 4001)
        }.problems(planDays: Self.days)
        #expect(problems[.placeName] != nil)
        #expect(problems[.address] != nil)
        #expect(problems[.notes] != nil)
        #expect(draft { $0.notes = "Line 1\nLine 2" }.problems(planDays: Self.days).isEmpty)
    }

    @Test(arguments: [
        ("https://example.com/menu", true), ("http://example.com", true), ("HTTPS://EXAMPLE.COM", true),
        ("example.com", false), ("ftp://example.com", false), ("https://", false), ("https://a@b.com", false),
        ("https://user:pw@b.com", false), ("javascript:alert(1)", false), ("mailto:a@b.com", false),
    ])
    func linksAreFullWebAddresses(url: String, valid: Bool) {
        #expect((EventDraft.validURL(url) != nil) == valid)
    }

    @Test func linkProblemsAreAboutTheirRow() {
        let good = EventLinkDraft(url: "https://example.com")
        let bad = EventLinkDraft(url: "example")
        let longLabel = EventLinkDraft(label: String(repeating: "l", count: 61), url: "https://example.com")
        let problems = draft { $0.links = [good, bad, longLabel] }.problems(planDays: Self.days)
        #expect(problems[.link(good.id)] == nil)
        #expect(problems[.link(bad.id)] != nil)
        #expect(problems[.link(longLabel.id)] != nil)
    }

    @Test func blankRowsAreLeftOutAndAtMostTenLinksAreSent() {
        let rows = (0..<11).map { EventLinkDraft(url: "https://example.com/\($0)") }
        #expect(draft { $0.links = rows }.problems(planDays: Self.days)[.links] != nil)
        let withBlank = draft { $0.links = Array(rows.prefix(10)) + [EventLinkDraft(label: " ", url: "")] }
        #expect(withBlank.problems(planDays: Self.days).isEmpty)
        #expect(withBlank.sentLinkRows.count == 10)
    }

    @Test func theCreateBodyIsTrimmedAndLeavesOutWhatIsntThere() throws {
        let body = try #require(draft {
            $0.title = "  Dinner  "
            $0.placeName = "  "
            $0.links = [EventLinkDraft(label: " Menu ", url: " https://example.com/menu "), EventLinkDraft()]
        }.createBody(planDays: Self.days))

        let json = String(decoding: try JSONCoding.encoder().encode(body), as: UTF8.self)
        #expect(json == #"{"dayDate":"2026-12-12","links":[{"label":"Menu","url":"https:\/\/example.com\/menu"}],"title":"Dinner"}"#)
    }

    @Test func pickedPeopleAreSentEveryoneIsLeftOut() throws {
        let everyone = try #require(draft { _ in }.createBody(planDays: Self.days))
        #expect(everyone.attendeeIds == nil)
        let some = try #require(draft { $0.attendees = .only(["u-maya", "u-ben"]) }.createBody(planDays: Self.days))
        #expect(some.attendeeIds == ["u-ben", "u-maya"])
        let nobody = try #require(draft { $0.attendees = .only([]) }.createBody(planDays: Self.days))
        #expect(nobody.attendeeIds == [])
    }

    @Test func takingSomeoneOutOfEveryoneListsTheOthers() {
        let members = ["u-anna", "u-ben", "u-maya"]
        #expect(AttendeeChoice.everyone.toggling("u-ben", among: members) == .only(["u-anna", "u-maya"]))
        #expect(AttendeeChoice.only(["u-anna"]).toggling("u-ben", among: members) == .only(["u-anna", "u-ben"]))
        #expect(AttendeeChoice.only(["u-anna"]).toggling("u-anna", among: members) == .only([]))
    }

    @Test func anEventFillsTheForm() {
        let draft = EventDraft(event: ItineraryFixtures.tramDetail)
        #expect(draft.title == "Tram 28 to Alfama")
        #expect(draft.placeName == "")
        #expect(draft.attendees == .only(["u-anna", "u-ben"]))
    }
}
