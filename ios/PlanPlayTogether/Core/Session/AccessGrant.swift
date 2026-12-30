/// An access token together with the sign-in it belongs to, so a late answer for an old session can't end a newer one.
struct AccessGrant: Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let token: String
    /// Increases on every sign-in and sign-out (`AuthSession`).
    let generation: Int

    var description: String { "AccessGrant(generation: \(generation), <redacted>)" }
    var debugDescription: String { description }
}
