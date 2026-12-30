import Foundation

/// The signed-in user (contract §2 `UserProfile`). `handle` and `displayName` are missing until the profile is set
/// up (`profileComplete: false`). `avatarUrl` is a short-lived signed URL: show it, never store it.
struct UserProfile: Decodable, Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let id: String
    let handle: String?
    let displayName: String?
    let avatarUrl: URL?
    let bio: String?
    let paymentNote: String?
    let email: String?
    let phone: String?
    let profileComplete: Bool

    init(
        id: String, handle: String? = nil, displayName: String? = nil, avatarUrl: URL? = nil, bio: String? = nil,
        paymentNote: String? = nil, email: String? = nil, phone: String? = nil, profileComplete: Bool
    ) {
        self.id = id
        self.handle = handle
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.bio = bio
        self.paymentNote = paymentNote
        self.email = email
        self.phone = phone
        self.profileComplete = profileComplete
    }

    // Contact details, the payment note and the signed URL stay out of logs.
    var description: String { "UserProfile(id: \(id), profileComplete: \(profileComplete), <personal data redacted>)" }
    var debugDescription: String { description }
}
