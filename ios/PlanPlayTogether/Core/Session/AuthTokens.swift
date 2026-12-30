import Foundation

/// The signed-in session's tokens. Stored only in the Keychain; never logged (descriptions are redacted).
struct AuthTokens: Codable, Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let accessToken: String
    let refreshToken: String
    let accessTokenExpiresAt: Date

    init(accessToken: String, refreshToken: String, accessTokenExpiresAt: Date) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.accessTokenExpiresAt = accessTokenExpiresAt
    }

    /// From an `AuthResponse`, whose `expiresIn` counts seconds from when it was received.
    init(accessToken: String, refreshToken: String, expiresIn: Int, receivedAt: Date) {
        self.init(
            accessToken: accessToken,
            refreshToken: refreshToken,
            accessTokenExpiresAt: receivedAt.addingTimeInterval(TimeInterval(expiresIn)))
    }

    var description: String { "AuthTokens(accessTokenExpiresAt: \(accessTokenExpiresAt), <redacted>)" }
    var debugDescription: String { description }
}
