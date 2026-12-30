import Foundation
import Testing
@testable import PlanPlayTogether

struct CalendarDateTests {
    @Test func parsesTheWireForm() {
        #expect(CalendarDate("2026-12-13") == CalendarDate(year: 2026, month: 12, day: 13))
        #expect(CalendarDate("2028-02-29") != nil)
    }

    @Test(arguments: ["2026-02-30", "2027-02-29", "2026-13-01", "2026-1-01", "26-12-13", "2026/12/13", "2026-12-13T00:00",
                      "２０２６-12-13", ""])
    func refusesAnythingElse(_ text: String) {
        #expect(CalendarDate(text) == nil)
    }

    @Test func roundTripsThroughJSON() throws {
        let date = try #require(CalendarDate("2026-01-05"))
        let data = try JSONEncoder().encode([date])
        #expect(String(decoding: data, as: UTF8.self) == #"["2026-01-05"]"#)
        #expect(try JSONDecoder().decode([CalendarDate].self, from: data) == [date])
    }

    @Test func ordersAndCountsDays() throws {
        let start = try #require(CalendarDate("2026-12-30"))
        let end = try #require(CalendarDate("2027-01-02"))
        #expect(start < end)
        #expect(start.days(until: end) == 3)
        #expect(end.days(until: start) == -3)
        // Across a daylight-saving change the count stays whole days.
        #expect(try #require(CalendarDate("2026-03-28")).days(until: try #require(CalendarDate("2026-03-30"))) == 2)
    }

    @Test func takesTheDayFromTheTimeZone() {
        let instant = Date(timeIntervalSince1970: 1_797_116_400) // 2026-12-12 23:00 UTC
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!

        #expect(CalendarDate(instant, timeZone: CalendarDate.utc).description == "2026-12-12")
        #expect(CalendarDate(instant, timeZone: tokyo).description == "2026-12-13")
        // And back: a day picked in Tokyo is the same day again.
        let picked = CalendarDate(instant, timeZone: tokyo)
        #expect(CalendarDate(picked.date(timeZone: tokyo), timeZone: tokyo) == picked)
    }

    /// A date picker on a Buddhist, Japanese or Islamic calendar still hands over an instant: the plan day is
    /// its Gregorian date, never the other calendar's year or month.
    @Test(arguments: [Calendar.Identifier.buddhist, .japanese, .islamicUmmAlQura, .hebrew, .persian])
    func otherCalendarsGiveTheGregorianDay(_ identifier: Calendar.Identifier) throws {
        let zone = TimeZone(identifier: "Asia/Bangkok")!
        let day = try #require(CalendarDate("2026-12-12"))
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.era, .year, .month, .day], from: day.date(timeZone: zone))
        let picked = try #require(calendar.date(from: parts)) // what that calendar's picker would hand over

        #expect(CalendarDate(picked, timeZone: zone) == day)
    }

    @Test func plansDaysReadTheSameInEveryTimeZone() throws {
        let start = try #require(CalendarDate("2026-12-12"))
        let end = try #require(CalendarDate("2026-12-14"))
        let formatter = CalendarDateFormatter(locale: Locale(identifier: "en_US"))

        let single = formatter.string(from: start)
        #expect(single == "Dec 12, 2026")
        let range = formatter.string(from: start, to: end)
        #expect(range.contains("12") && range.contains("14"))
        #expect(!range.contains("11") && !range.contains("13"))
        #expect(formatter.string(from: start, to: start) == single)
    }

    @Test func showsTheUsersOwnCalendar() throws {
        let day = try #require(CalendarDate("2026-12-12"))
        let thai = CalendarDateFormatter(locale: Locale(identifier: "th_TH")).string(from: day)
        #expect(thai.contains("2569")) // Buddhist era, same day
        #expect(thai.contains("12"))
    }

    @Test func userSummariesShowAPlaceholderUntilTheProfileIsSetUp() {
        #expect(UserSummary(id: "1").name == "New member")
        #expect(UserSummary(id: "1").initials == "?")
        #expect(UserSummary(id: "2", displayName: "Anna Maria Schmidt").initials == "AM")
        #expect(UserSummary(id: "3", displayName: "ben").initials == "B")
    }
}
