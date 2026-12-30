/// How the sign-in code is sent (`POST /auth/otp/request` `channel`).
enum SignInChannel: String, Codable, CaseIterable, Hashable, Sendable {
    case email = "EMAIL"
    case sms = "SMS"
}
