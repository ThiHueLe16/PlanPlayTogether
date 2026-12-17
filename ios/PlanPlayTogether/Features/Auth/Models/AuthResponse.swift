/// `AuthResponse` of `otp/verify` and `magic-link/verify` (contract §3). Never logged.
struct AuthResponse: Decodable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int
    let user: UserProfile
    let isNewUser: Bool

    var description: String { "AuthResponse(isNewUser: \(isNewUser), <redacted>)" }
    var debugDescription: String { description }
}
