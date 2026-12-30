/// The parts of `POST /auth/refresh`'s `AuthResponse` the session needs (the user profile is ignored here).
struct TokenRefreshResponse: Decodable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int

    static func endpoint(refreshToken: String) -> Endpoint<TokenRefreshResponse> {
        Endpoint(.post, "/auth/refresh", body: TokenRefreshRequest(refreshToken: refreshToken), requiresAuth: false)
    }

    var description: String { "TokenRefreshResponse(expiresIn: \(expiresIn), <redacted>)" }
    var debugDescription: String { description }
}
