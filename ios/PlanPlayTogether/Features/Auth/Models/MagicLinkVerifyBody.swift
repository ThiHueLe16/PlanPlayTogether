/// Body of `POST /auth/magic-link/verify`. Never logged.
struct MagicLinkVerifyBody: Encodable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let token: String

    var description: String { "MagicLinkVerifyBody(<redacted>)" }
    var debugDescription: String { description }
}
