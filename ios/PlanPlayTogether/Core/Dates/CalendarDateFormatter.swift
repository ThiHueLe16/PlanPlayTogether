import Foundation

/// Shows plan days in the user's locale: "13 Dec 2026", "12 – 14 Dec 2026".
///
/// A plan day has no time zone: it is placed at UTC midnight and formatted in UTC, so it reads the same on every
/// device (formatting in the device's zone would show the day before anywhere west of UTC).
struct CalendarDateFormatter: Sendable {
    var locale: Locale = .current

    func string(from date: CalendarDate) -> String {
        date.date(timeZone: CalendarDate.utc).formatted(
            Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar,
                             timeZone: CalendarDate.utc))
    }

    func string(from start: CalendarDate, to end: CalendarDate) -> String {
        guard start != end else { return string(from: start) }
        let style = Date.IntervalFormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: calendar, timeZone: CalendarDate.utc)
        return (start.date(timeZone: CalendarDate.utc)..<end.date(timeZone: CalendarDate.utc)).formatted(style)
    }

    /// The user's own calendar (it may be Buddhist or Japanese), placed in UTC like the dates.
    private var calendar: Calendar {
        var calendar = locale.calendar
        calendar.timeZone = CalendarDate.utc
        return calendar
    }
}
