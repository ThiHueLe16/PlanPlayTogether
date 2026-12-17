import Foundation

/// The sign-in link from the email (contract §3): `https://ppt.app/auth/verify?token=…`, and in Debug builds
/// `ppt://auth/verify?token=…`.
enum MagicLink {
    private static let maxTokenLength = 200

    /// The link's token, or `nil` if `url` is not a sign-in link.
    static func token(from url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let scheme = components.scheme?.lowercased()
        let host = components.host?.lowercased()
        let isLink = (scheme == "https" && host == "ppt.app" && components.path == "/auth/verify")
            || (scheme == "ppt" && host == "auth" && components.path == "/verify")
        guard isLink,
              let token = components.queryItems?.first(where: { $0.name == "token" })?.value,
              !token.isEmpty, token.count <= maxTokenLength else { return nil }
        return token
    }
}
