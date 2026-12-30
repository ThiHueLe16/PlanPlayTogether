import Foundation

/// Exchanges a refresh token for new tokens over `POST /auth/refresh` (public: no bearer token).
struct TokenRefreshCall: Sendable {
    let factory: RequestFactory
    let transport: any HTTPTransport
    let now: @Sendable () -> Date

    func callAsFunction(_ refreshToken: String) async throws(APIError) -> AuthTokens {
        let request = try factory.request(for: TokenRefreshResponse.endpoint(refreshToken: refreshToken), accessToken: nil)
        let (data, response) = try await transport.perform(request)
        let body = try ResponseReader().read(TokenRefreshResponse.self, data: data, response: response)
        return AuthTokens(
            accessToken: body.accessToken, refreshToken: body.refreshToken,
            expiresIn: body.expiresIn, receivedAt: now())
    }
}
