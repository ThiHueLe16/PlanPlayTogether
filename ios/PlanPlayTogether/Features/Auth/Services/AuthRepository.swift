/// Signing in with a code or a magic link, and ending a session on the server.
protocol AuthRepository: Sendable {
    /// Sends a code (and, for email, a magic link) to `identifier`.
    func requestCode(_ identifier: SignInIdentifier) async throws(APIError) -> OtpChallenge

    func verifyCode(_ code: String, challengeId: String) async throws(APIError) -> SignInResult

    func verifyMagicLink(token: String) async throws(APIError) -> SignInResult

    /// Best effort: the device already dropped the tokens, so a failure here changes nothing for the user.
    func logout(refreshToken: String) async
}
