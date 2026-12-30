import Foundation

/// Shows plan times in the user's locale ("14:30", "2:30 PM"). Like plan days they have no time zone: placed and
/// formatted in UTC, so a time never shifts.
struct ClockTimeFormatter: Sendable {
    var locale: Locale = .current

    func string(from time: ClockTime) -> String {
        time.date(timeZone: CalendarDate.utc).formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: CalendarDate.utc))
    }

    /// "14:30", or "14:30 – 16:00" with an end.
    func string(from start: ClockTime, to end: ClockTime?) -> String {
        guard let end else { return string(from: start) }
        return "\(string(from: start)) – \(string(from: end))"
    }
}
