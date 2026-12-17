/// Body of `POST /auth/logout`. Never logged.
struct LogoutBody: Encodable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let refreshToken: String

    var description: String { "LogoutBody(<redacted>)" }
    var debugDescription: String { description }
}
