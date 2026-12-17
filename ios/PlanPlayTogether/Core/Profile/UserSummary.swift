import Foundation

/// A person wherever one is shown (contract §2 `UserSummary`). `handle` and `displayName` are missing while their
/// profile is incomplete; `avatarUrl` is a short-lived signed URL (show it, never store it).
struct UserSummary: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    let handle: String?
    let displayName: String?
    let avatarUrl: URL?
    let isFormerMember: Bool

    init(id: String, handle: String? = nil, displayName: String? = nil, avatarUrl: URL? = nil, isFormerMember: Bool = false) {
        self.id = id
        self.handle = handle
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.isFormerMember = isFormerMember
    }

    /// The name to show: the display name, else a neutral placeholder (contract §2).
    var name: String {
        displayName ?? String(localized: "New member")
    }

    /// Up to two letters for an avatar without a photo.
    var initials: String {
        guard let displayName else { return "?" }
        let letters = displayName.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}
