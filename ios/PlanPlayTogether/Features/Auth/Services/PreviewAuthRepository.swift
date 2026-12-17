import Foundation

/// For SwiftUI previews: answers at once, with fixed data.
struct PreviewAuthRepository: AuthRepository {
    static let profile = UserProfile(id: "preview-user", email: "anna@mail.com", profileComplete: false)

    func requestCode(_ identifier: SignInIdentifier) async throws(APIError) -> OtpChallenge {
        OtpChallenge(challengeId: "preview-challenge", expiresAt: Date().addingTimeInterval(600))
    }

    func verifyCode(_ code: String, challengeId: String) async throws(APIError) -> SignInResult {
        Self.result
    }

    func verifyMagicLink(token: String) async throws(APIError) -> SignInResult {
        Self.result
    }

    func logout(refreshToken: String) async {}

    private static var result: SignInResult {
        SignInResult(
            tokens: AuthTokens(accessToken: "preview", refreshToken: "preview", accessTokenExpiresAt: .distantFuture),
            profile: profile, isNewUser: true)
    }
}
