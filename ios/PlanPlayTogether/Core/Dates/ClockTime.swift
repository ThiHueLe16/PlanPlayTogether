import Foundation

/// A time of day without a date or time zone (contract §1 `time`: `"12:00"`, 24h), local to the plan.
struct ClockTime: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    let hour: Int
    let minute: Int

    init?(hour: Int, minute: Int) {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    /// The wire form `HH:mm`; `HH:mm:ss` is read too (its seconds dropped, as the server drops them).
    init?(_ text: String) {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count), parts.allSatisfy({ $0.count == 2 }),
              parts.allSatisfy({ $0.unicodeScalars.allSatisfy { ("0"..."9").contains($0) } }),
              let hour = Int(parts[0]), let minute = Int(parts[1]) else { return nil }
        if parts.count == 3, let second = Int(parts[2]), second > 59 { return nil }
        self.init(hour: hour, minute: minute)
    }

    /// The time of day `date` shows in `timeZone` (a time picker's value).
    init(_ date: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.hour, .minute], from: date)
        self = ClockTime(hour: components.hour ?? 0, minute: components.minute ?? 0) ?? ClockTime(hour: 0, minute: 0)!
    }

    var description: String {
        String(format: "%02d:%02d", hour, minute)
    }

    var minutesSinceMidnight: Int { hour * 60 + minute }

    /// This time on an arbitrary fixed day in `timeZone`, for a time picker (which needs a `Date`).
    func date(timeZone: TimeZone = .current) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = DateComponents(year: 2000, month: 1, day: 1, hour: hour, minute: minute)
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    static func < (lhs: ClockTime, rhs: ClockTime) -> Bool {
        lhs.minutesSinceMidnight < rhs.minutesSinceMidnight
    }

    init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let time = ClockTime(text) else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath, debugDescription: "Expected HH:mm, got \(text)"))
        }
        self = time
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
