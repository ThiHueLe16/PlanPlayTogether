/// Body of `POST /auth/otp/verify`. The code is a secret: never logged.
struct OtpVerifyBody: Encodable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let challengeId: String
    let code: String

    var description: String { "OtpVerifyBody(challengeId: \(challengeId), <redacted>)" }
    var debugDescription: String { description }
}
