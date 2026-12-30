/// Body of `POST /auth/otp/request`. The identifier is personal data: never logged.
struct OtpRequestBody: Encodable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let channel: SignInChannel
    let identifier: String

    init(_ identifier: SignInIdentifier) {
        channel = identifier.channel
        self.identifier = identifier.value
    }

    var description: String { "OtpRequestBody(\(channel.rawValue), <redacted>)" }
    var debugDescription: String { description }
}
