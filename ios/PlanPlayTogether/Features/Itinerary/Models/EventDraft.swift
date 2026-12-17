import Foundation

/// What the event form holds, and the event-field rules the app can check (contract §7): trimmed; lengths in code
/// points; place name and link labels on one line; an end time needs a start before it; at most 10 links, each an
/// absolute http(s) URL with a host and no user info. Invisible characters are left to the server.
struct EventDraft: Hashable, Sendable {
    static let maxTitle = 120
    static let maxPlaceName = 120
    static let maxAddress = 300
    static let maxNotes = 4000
    static let maxLinks = 10
    static let maxLinkLabel = 60
    static let maxURL = 2048

    var title = ""
    /// `nil`: Ideas.
    var dayDate: CalendarDate?
    var startTime: ClockTime?
    var endTime: ClockTime?
    var placeName = ""
    var address = ""
    var notes = ""
    var links: [EventLinkDraft] = []
    /// Only sent on create; afterwards "who's going" has its own screen.
    var attendees: AttendeeChoice = .everyone

    init(dayDate: CalendarDate? = nil) {
        self.dayDate = dayDate
    }

    /// The form filled with an event's current values, for editing it.
    init(event: EventDetail) {
        let summary = event.summary
        title = summary.title
        dayDate = summary.dayDate
        startTime = summary.startTime
        endTime = summary.endTime
        placeName = summary.placeName ?? ""
        address = summary.address ?? ""
        notes = event.notes ?? ""
        links = event.links.map(EventLinkDraft.init)
        attendees = summary.everyoneGoing ? .everyone : .only(Set(event.attendees.map(\.id)))
    }

    var normalizedTitle: String { Self.trimmed(title) }
    var normalizedPlaceName: String? { Self.trimmedOrNil(placeName) }
    var normalizedAddress: String? { Self.trimmedOrNil(address) }
    var normalizedNotes: String? { Self.trimmedOrNil(notes) }

    /// The rows that are sent (blank ones are left out), in order: the server's `links[i]` is the i-th of these.
    var sentLinkRows: [EventLinkDraft] { links.filter { !$0.isBlank } }

    /// The links as sent; rows whose URL can't be read are left out (they are a problem first).
    var normalizedLinks: [EventLink] {
        sentLinkRows.compactMap { row in
            Self.validURL(row.url).map { EventLink(label: Self.trimmedOrNil(row.label), url: $0) }
        }
    }

    /// The first problem per field; empty when the draft can be sent. `planDays` are the days an event may be on;
    /// `keptDay`, the day an edited event already is on, stays acceptable (the plan's days may be newer than the
    /// ones this screen knows).
    func problems(planDays: [CalendarDate], keptDay: CalendarDate? = nil) -> [EventField: String] {
        var problems: [EventField: String] = [:]
        let title = normalizedTitle
        if title.isEmpty || title.unicodeScalars.count > Self.maxTitle || title.contains(where: \.isNewline) {
            problems[.title] = String(localized: "Give the event a title (up to \(Self.maxTitle) characters).")
        }
        if let dayDate, dayDate != keptDay, !planDays.contains(dayDate) {
            problems[.dayDate] = String(localized: "Pick a day of the plan, or Ideas.")
        }
        if let endTime {
            if let startTime {
                if endTime <= startTime {
                    problems[.endTime] = String(localized: "The event must end after it starts.")
                }
            } else {
                problems[.endTime] = String(localized: "Add a start time first.")
            }
        }
        let placeName = Self.trimmed(self.placeName)
        if placeName.unicodeScalars.count > Self.maxPlaceName || placeName.contains(where: \.isNewline) {
            problems[.placeName] = String(localized: "Use one line of up to \(Self.maxPlaceName) characters.")
        }
        if Self.trimmed(address).unicodeScalars.count > Self.maxAddress {
            problems[.address] = String(localized: "Use up to \(Self.maxAddress) characters.")
        }
        if Self.trimmed(notes).unicodeScalars.count > Self.maxNotes {
            problems[.notes] = String(localized: "Use up to \(Self.maxNotes) characters.")
        }
        let rows = sentLinkRows
        if rows.count > Self.maxLinks {
            problems[.links] = String(localized: "An event can have up to \(Self.maxLinks) links.")
        }
        for row in rows {
            let label = Self.trimmed(row.label)
            if Self.validURL(row.url) == nil {
                problems[.link(row.id)] = String(localized: "Enter a full web address, like https://example.com.")
            } else if label.unicodeScalars.count > Self.maxLinkLabel || label.contains(where: \.isNewline) {
                problems[.link(row.id)] = String(localized: "Use a label of one line, up to \(Self.maxLinkLabel) characters.")
            }
        }
        return problems
    }

    /// The fields whose value differs from `other`'s (as typed).
    func changedFields(from other: EventDraft) -> Set<EventField> {
        var fields: Set<EventField> = []
        if title != other.title { fields.insert(.title) }
        if dayDate != other.dayDate { fields.insert(.dayDate) }
        if startTime != other.startTime { fields.insert(.startTime) }
        if endTime != other.endTime { fields.insert(.endTime) }
        if placeName != other.placeName { fields.insert(.placeName) }
        if address != other.address { fields.insert(.address) }
        if notes != other.notes { fields.insert(.notes) }
        if links != other.links { fields.insert(.links) }
        if attendees != other.attendees { fields.insert(.attendees) }
        return fields
    }

    /// Copies one field's value from `other`.
    mutating func take(_ field: EventField, from other: EventDraft) {
        switch field {
        case .title: title = other.title
        case .dayDate: dayDate = other.dayDate
        case .startTime: startTime = other.startTime
        case .endTime: endTime = other.endTime
        case .placeName: placeName = other.placeName
        case .address: address = other.address
        case .notes: notes = other.notes
        case .links, .link: links = other.links
        case .attendees: attendees = other.attendees
        }
    }

    /// The create body, or `nil` while there are problems.
    func createBody(planDays: [CalendarDate]) -> CreateEventBody? {
        guard problems(planDays: planDays).isEmpty else { return nil }
        let links = normalizedLinks
        let attendeeIds: [String]? = switch attendees {
        case .everyone: nil
        case .only(let ids): ids.sorted()
        }
        return CreateEventBody(
            dayDate: dayDate, startTime: startTime, endTime: endTime, title: normalizedTitle,
            placeName: normalizedPlaceName, address: normalizedAddress, notes: normalizedNotes,
            links: links.isEmpty ? nil : links, attendeeIds: attendeeIds)
    }

    /// An absolute `http`/`https` URL with a host and no user info, up to 2048 code points as sent (contract §7):
    /// iOS percent-encodes what it must, so the sent form can be longer than the typed one.
    static func validURL(_ text: String) -> URL? {
        let text = trimmed(text)
        guard !text.isEmpty, let url = URL(string: text), url.absoluteString.unicodeScalars.count <= maxURL,
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host(), !host.isEmpty, url.user() == nil, url.password() == nil else { return nil }
        return url
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func trimmedOrNil(_ text: String) -> String? {
        let value = trimmed(text)
        return value.isEmpty ? nil : value
    }
}
