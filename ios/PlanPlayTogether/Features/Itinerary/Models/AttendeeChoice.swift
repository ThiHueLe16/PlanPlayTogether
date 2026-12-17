/// Who goes to an event: every ACTIVE member, or exactly the listed people (possibly nobody).
enum AttendeeChoice: Hashable, Sendable {
    case everyone
    case only(Set<String>)

    func contains(_ userId: String) -> Bool {
        switch self {
        case .everyone: true
        case .only(let ids): ids.contains(userId)
        }
    }

    /// `userId` added or taken out (taking someone out of "everyone" lists all the others).
    func toggling(_ userId: String, among memberIds: [String]) -> AttendeeChoice {
        switch self {
        case .everyone:
            return .only(Set(memberIds).subtracting([userId]))
        case .only(var ids):
            if ids.remove(userId) == nil { ids.insert(userId) }
            return .only(ids)
        }
    }
}
