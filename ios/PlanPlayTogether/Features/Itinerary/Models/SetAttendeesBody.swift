/// Body of `PUT /events/{eventId}/attendees`: exactly one of `{"everyone": true}` and `{"userIds": [...]}`.
struct SetAttendeesBody: Encodable, Hashable, Sendable {
    let choice: AttendeeChoice

    private enum CodingKeys: String, CodingKey {
        case everyone, userIds
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch choice {
        case .everyone: try container.encode(true, forKey: .everyone)
        case .only(let ids): try container.encode(ids.sorted(), forKey: .userIds)
        }
    }
}
