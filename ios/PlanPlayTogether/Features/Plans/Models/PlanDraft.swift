import Foundation

/// What the create form holds, and the plan-field rules the app can check (contract §6, backend `PlanFieldRules`):
/// trimmed; lengths in code points; destination on one line; end on or after start, at most 366 days in all;
/// an allowlisted currency. Invisible characters are left to the server, whose field error is shown.
struct PlanDraft: Hashable, Sendable {
    static let maxTitle = 100
    static let maxDestination = 120
    static let maxDescription = 2000
    /// `endDate − startDate` in days (366 days including both ends).
    static let maxSpanDays = 365

    var title = ""
    var destination = ""
    var description = ""
    var startDate: CalendarDate
    var endDate: CalendarDate
    var currency: String

    init(startDate: CalendarDate, endDate: CalendarDate? = nil, currency: String) {
        self.startDate = startDate
        self.endDate = endDate ?? startDate
        self.currency = currency
    }

    /// The first problem per field; empty when the draft can be sent.
    var problems: [PlanField: String] {
        var problems: [PlanField: String] = [:]
        let title = Self.trimmed(self.title)
        if title.isEmpty || title.unicodeScalars.count > Self.maxTitle {
            problems[.title] = String(localized: "Give the plan a title (up to \(Self.maxTitle) characters).")
        }
        let destination = Self.trimmed(self.destination)
        if destination.unicodeScalars.count > Self.maxDestination || destination.contains(where: \.isNewline) {
            problems[.destination] = String(localized: "Use one line of up to \(Self.maxDestination) characters.")
        }
        if Self.trimmed(description).unicodeScalars.count > Self.maxDescription {
            problems[.description] = String(localized: "Use up to \(Self.maxDescription) characters.")
        }
        if endDate < startDate {
            problems[.endDate] = String(localized: "The plan can't end before it starts.")
        } else if startDate.days(until: endDate) > Self.maxSpanDays {
            problems[.endDate] = String(localized: "A plan can span at most 366 days.")
        }
        if !CurrencyMinorUnits.isSupported(currency) {
            problems[.currency] = String(localized: "Pick a currency.")
        }
        return problems
    }

    /// The request body, or `nil` while there are problems.
    func body(coverMediaId: String? = nil) -> CreatePlanBody? {
        guard problems.isEmpty else { return nil }
        return CreatePlanBody(
            title: Self.trimmed(title), description: Self.trimmedOrNil(description),
            destination: Self.trimmedOrNil(destination), startDate: startDate, endDate: endDate,
            currency: currency, coverMediaId: coverMediaId)
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func trimmedOrNil(_ text: String) -> String? {
        let value = trimmed(text)
        return value.isEmpty ? nil : value
    }
}
