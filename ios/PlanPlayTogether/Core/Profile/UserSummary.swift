import Foundation

/// A person wherever one is shown (contract §2 `UserSummary`). `handle` and `displayName` are missing while their
/// profile is incomplete; `avatarUrl` is a short-lived signed URL (show it, never store it). A guest (someone added
/// by name, without an account yet) has only a display name; the server sends `isGuest` only for them.
struct UserSummary: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    let handle: String?
    let displayName: String?
    let avatarUrl: URL?
    let isFormerMember: Bool
    let isGuest: Bool

    init(
        id: String, handle: String? = nil, displayName: String? = nil, avatarUrl: URL? = nil,
        isFormerMember: Bool = false, isGuest: Bool = false
    ) {
        self.id = id
        self.handle = handle
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.isFormerMember = isFormerMember
        self.isGuest = isGuest
    }

    private enum CodingKeys: String, CodingKey {
        case id, handle, displayName, avatarUrl, isFormerMember, isGuest
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        handle = try container.decodeIfPresent(String.self, forKey: .handle)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
        avatarUrl = try container.decodeIfPresent(URL.self, forKey: .avatarUrl)
        isFormerMember = try container.decode(Bool.self, forKey: .isFormerMember)
        isGuest = try container.decodeIfPresent(Bool.self, forKey: .isGuest) ?? false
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
