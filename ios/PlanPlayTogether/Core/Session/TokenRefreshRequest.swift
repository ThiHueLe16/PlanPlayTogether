/// Body of `POST /auth/refresh`.
struct TokenRefreshRequest: Encodable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let refreshToken: String

    var description: String { "TokenRefreshRequest(<redacted>)" }
    var debugDescription: String { description }
}
