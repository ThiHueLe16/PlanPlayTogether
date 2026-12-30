import Foundation

/// Body of `PATCH /events/{eventId}`: the `version` it is based on plus only the fields that changed (contract §1,
/// §7). `dayDate` cleared moves the event to Ideas; links cleared means no links. Who's going has its own call.
/// The app doesn't edit coordinates: when the place or address changes, old ones are cleared (they'd point to the
/// old place).
struct UpdateEventBody: Encodable, Hashable, Sendable {
    let version: Int
    var dayDate: PatchValue<CalendarDate> = .unchanged
    var startTime: PatchValue<ClockTime> = .unchanged
    var endTime: PatchValue<ClockTime> = .unchanged
    var title: PatchValue<String> = .unchanged
    var placeName: PatchValue<String> = .unchanged
    var address: PatchValue<String> = .unchanged
    var notes: PatchValue<String> = .unchanged
    var links: PatchValue<[EventLink]> = .unchanged
    var lat: PatchValue<Decimal> = .unchanged
    var lng: PatchValue<Decimal> = .unchanged

    private enum CodingKeys: String, CodingKey {
        case version, dayDate, startTime, endTime, title, placeName, address, notes, links, lat, lng
    }

    init(version: Int) {
        self.version = version
    }

    /// What turns `event` into `draft` (already valid).
    init(from event: EventDetail, to draft: EventDraft) {
        let summary = event.summary
        version = summary.version
        dayDate = .change(from: summary.dayDate, to: draft.dayDate)
        startTime = .change(from: summary.startTime, to: draft.startTime)
        endTime = .change(from: summary.endTime, to: draft.endTime)
        title = .change(from: summary.title, to: draft.normalizedTitle)
        placeName = .change(from: summary.placeName, to: draft.normalizedPlaceName)
        address = .change(from: summary.address, to: draft.normalizedAddress)
        notes = .change(from: event.notes, to: draft.normalizedNotes)
        let newLinks = draft.normalizedLinks
        links = .change(from: event.links.isEmpty ? nil : event.links, to: newLinks.isEmpty ? nil : newLinks)
        if summary.lat != nil || summary.lng != nil, !placeName.isUnchanged || !address.isUnchanged {
            lat = .clear
            lng = .clear
        }
    }

    /// The form fields this body changes.
    var changedFields: Set<EventField> {
        var fields: Set<EventField> = []
        if !dayDate.isUnchanged { fields.insert(.dayDate) }
        if !startTime.isUnchanged { fields.insert(.startTime) }
        if !endTime.isUnchanged { fields.insert(.endTime) }
        if !title.isUnchanged { fields.insert(.title) }
        if !placeName.isUnchanged { fields.insert(.placeName) }
        if !address.isUnchanged { fields.insert(.address) }
        if !notes.isUnchanged { fields.insert(.notes) }
        if !links.isUnchanged { fields.insert(.links) }
        return fields
    }

    var isEmpty: Bool { changedFields.isEmpty }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(dayDate, forKey: .dayDate)
        try container.encode(startTime, forKey: .startTime)
        try container.encode(endTime, forKey: .endTime)
        try container.encode(title, forKey: .title)
        try container.encode(placeName, forKey: .placeName)
        try container.encode(address, forKey: .address)
        try container.encode(notes, forKey: .notes)
        try container.encode(links, forKey: .links)
        try container.encode(lat, forKey: .lat)
        try container.encode(lng, forKey: .lng)
    }
}
