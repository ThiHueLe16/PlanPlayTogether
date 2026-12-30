import Foundation

/// The answer to `POST /auth/otp/request`: which challenge the code belongs to, and until when it is valid.
struct OtpChallenge: Decodable, Hashable, Sendable {
    let challengeId: String
    let expiresAt: Date
}
