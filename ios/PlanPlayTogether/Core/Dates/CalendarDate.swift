import Foundation

/// A day without a time or time zone (contract §1 `date`: `"2026-12-13"`), local to the plan. Never converted
/// through an instant, so it never shifts by a day across time zones.
struct CalendarDate: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    /// A valid Gregorian date only (`2026-02-30` is `nil`).
    init?(year: Int, month: Int, day: Int) {
        let components = DateComponents(year: year, month: month, day: day)
        guard (1...9999).contains(year), components.isValidDate(in: Self.gregorian) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// The wire form `yyyy-MM-dd`.
    init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.unicodeScalars.allSatisfy { ("0"..."9").contains($0) } }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        self.init(year: year, month: month, day: day)
    }

    /// The day `date` falls on in `timeZone`, e.g. "today" or a date picker's value. Always read as a Gregorian
    /// date, whatever calendar the user's device shows (Buddhist, Japanese, Islamic …): the wire form is Gregorian.
    init(_ date: Date, timeZone: TimeZone = .current) {
        let components = Self.gregorian(in: timeZone).dateComponents([.year, .month, .day], from: date)
        let year = min(max(components.year ?? 1970, 1), 9999)
        let month = components.month ?? 1
        let day = components.day ?? 1
        self = CalendarDate(year: year, month: month, day: day) ?? CalendarDate(year: 1970, month: 1, day: 1)!
    }

    var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Midnight of this day in `timeZone`, for a date picker (which may show it in any calendar).
    func date(timeZone: TimeZone = .current) -> Date {
        Self.gregorian(in: timeZone).date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    /// Whole days from `self` to `other` (negative if `other` is earlier).
    func days(until other: CalendarDate) -> Int {
        let utc = Self.gregorian
        return utc.dateComponents([.day], from: date(timeZone: Self.utc), to: other.date(timeZone: Self.utc)).day ?? 0
    }

    static func < (lhs: CalendarDate, rhs: CalendarDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let date = CalendarDate(text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected yyyy-MM-dd, got '\(text)'.")
        }
        self = date
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    static let utc = TimeZone(identifier: "UTC")!

    /// Gregorian in UTC: day arithmetic without daylight-saving gaps.
    private static let gregorian = gregorian(in: utc)

    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
