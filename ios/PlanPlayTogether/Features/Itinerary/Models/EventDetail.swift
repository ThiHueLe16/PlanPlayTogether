import Foundation

/// One event with everything its screen shows (contract §7 `EventDetail` = `EventSummary` + these fields).
struct EventDetail: Decodable, Hashable, Sendable, Identifiable {
    /// The most photos an event can have (contract §7).
    static let maxPhotos = 200

    let summary: EventSummary
    let notes: String?
    let links: [EventLink]
    /// The listed people; empty when everyone goes. People who left stay listed with `isFormerMember`.
    let attendees: [UserSummary]
    let createdBy: UserSummary
    /// Oldest first.
    let photos: [EventPhoto]

    private enum CodingKeys: String, CodingKey {
        case notes, links, attendees, createdBy, photos
    }

    init(
        summary: EventSummary, notes: String?, links: [EventLink], attendees: [UserSummary], createdBy: UserSummary,
        photos: [EventPhoto]
    ) {
        self.summary = summary
        self.notes = notes
        self.links = links
        self.attendees = attendees
        self.createdBy = createdBy
        self.photos = photos
    }

    init(from decoder: any Decoder) throws {
        summary = try EventSummary(from: decoder)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        links = try container.decodeIfPresent([EventLink].self, forKey: .links) ?? []
        attendees = try container.decodeIfPresent([UserSummary].self, forKey: .attendees) ?? []
        createdBy = try container.decode(UserSummary.self, forKey: .createdBy)
        photos = try container.decodeIfPresent([EventPhoto].self, forKey: .photos) ?? []
    }

    var id: String { summary.id }

    /// Whether `userId` is going: everyone is, or they are listed.
    func isGoing(_ userId: String) -> Bool {
        summary.everyoneGoing || attendees.contains { $0.id == userId }
    }
}
