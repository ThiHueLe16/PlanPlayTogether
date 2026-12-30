import Foundation

struct LiveAuthRepository: AuthRepository {
    let api: APIClient
    var now: @Sendable () -> Date = Date.init

    func requestCode(_ identifier: SignInIdentifier) async throws(APIError) -> OtpChallenge {
        try await api.send(AuthEndpoints.requestCode(identifier))
    }

    func verifyCode(_ code: String, challengeId: String) async throws(APIError) -> SignInResult {
        result(try await api.send(AuthEndpoints.verifyCode(code, challengeId: challengeId)))
    }

    func verifyMagicLink(token: String) async throws(APIError) -> SignInResult {
        result(try await api.send(AuthEndpoints.verifyMagicLink(token: token)))
    }

    func logout(refreshToken: String) async {
        _ = try? await api.send(AuthEndpoints.logout(refreshToken: refreshToken))
    }

    /// `expiresIn` counts from when the answer arrived.
    private func result(_ response: AuthResponse) -> SignInResult {
        SignInResult(
            tokens: AuthTokens(
                accessToken: response.accessToken, refreshToken: response.refreshToken,
                expiresIn: response.expiresIn, receivedAt: now()),
            profile: response.user,
            isNewUser: response.isNewUser)
    }
}
