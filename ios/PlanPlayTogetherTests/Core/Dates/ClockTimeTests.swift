import Foundation
import Testing
@testable import PlanPlayTogether

struct ClockTimeTests {
    @Test func readsTheWireFormAndDropsSeconds() {
        #expect(ClockTime("09:05") == ClockTime(hour: 9, minute: 5))
        #expect(ClockTime("23:59:30") == ClockTime(hour: 23, minute: 59))
        #expect(ClockTime("00:00")?.description == "00:00")
    }

    @Test(arguments: ["24:00", "12:60", "9:05", "12:5", "12-30", "", "ab:cd", "12:30:61", "١٢:٣٠"])
    func refusesWhatIsntATime(_ text: String) {
        #expect(ClockTime(text) == nil)
    }

    @Test func encodesAsHoursAndMinutes() throws {
        let data = try JSONCoding.encoder().encode([ClockTime(hour: 7, minute: 0)!])
        #expect(String(decoding: data, as: UTF8.self) == #"["07:00"]"#)
        #expect(try JSONCoding.decoder().decode([ClockTime].self, from: Data(#"["18:45"]"#.utf8)) == [ClockTime(hour: 18, minute: 45)!])
    }

    @Test func ordersByTimeOfDay() {
        #expect(ClockTime(hour: 9, minute: 59)! < ClockTime(hour: 10, minute: 0)!)
    }

    @Test func aPickersValueRoundTripsInAnyTimeZone() {
        for zone in ["America/Los_Angeles", "Asia/Kolkata", "Pacific/Kiritimati"] {
            let timeZone = TimeZone(identifier: zone)!
            let time = ClockTime(hour: 0, minute: 30)!
            #expect(ClockTime(time.date(timeZone: timeZone), timeZone: timeZone) == time)
        }
    }

    @Test func formatsInTheLocaleWithoutShifting() {
        let time = ClockTime(hour: 14, minute: 30)!
        #expect(ClockTimeFormatter(locale: Locale(identifier: "de_DE")).string(from: time) == "14:30")
        let american = ClockTimeFormatter(locale: Locale(identifier: "en_US")).string(from: time)
        #expect(american.contains("2:30"))
    }
}
