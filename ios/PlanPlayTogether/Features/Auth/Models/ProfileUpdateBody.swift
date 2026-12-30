/// Body of `PATCH /users/me` for profile setup. Absent (`nil`) fields are left out, so they stay unchanged.
struct ProfileUpdateBody: Encodable, Hashable, Sendable {
    var handle: String?
    var displayName: String?
    var avatarMediaId: String?
}
