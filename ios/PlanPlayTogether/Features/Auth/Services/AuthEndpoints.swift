/// The public auth calls (contract §3): no bearer token.
enum AuthEndpoints {
    static func requestCode(_ identifier: SignInIdentifier) -> Endpoint<OtpChallenge> {
        Endpoint(.post, "/auth/otp/request", body: OtpRequestBody(identifier), requiresAuth: false)
    }

    static func verifyCode(_ code: String, challengeId: String) -> Endpoint<AuthResponse> {
        Endpoint(.post, "/auth/otp/verify", body: OtpVerifyBody(challengeId: challengeId, code: code),
                 requiresAuth: false)
    }

    static func verifyMagicLink(token: String) -> Endpoint<AuthResponse> {
        Endpoint(.post, "/auth/magic-link/verify", body: MagicLinkVerifyBody(token: token), requiresAuth: false)
    }

    static func logout(refreshToken: String) -> Endpoint<EmptyResponse> {
        Endpoint(.post, "/auth/logout", body: LogoutBody(refreshToken: refreshToken), requiresAuth: false)
    }
}
