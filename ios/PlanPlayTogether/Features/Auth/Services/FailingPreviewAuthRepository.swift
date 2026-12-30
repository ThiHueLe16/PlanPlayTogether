import Foundation

/// For previews of failures: every call answers `410 OTP_EXPIRED`.
struct FailingPreviewAuthRepository: AuthRepository {
    private static let expired = APIError.server(APIServerError(
        status: 410, code: .otpExpired, message: "This code has expired.", details: nil, traceId: nil,
        retryAfterSeconds: nil))

    func requestCode(_ identifier: SignInIdentifier) async throws(APIError) -> OtpChallenge { throw Self.expired }

    func verifyCode(_ code: String, challengeId: String) async throws(APIError) -> SignInResult { throw Self.expired }

    func verifyMagicLink(token: String) async throws(APIError) -> SignInResult { throw Self.expired }

    func logout(refreshToken: String) async {}
}
