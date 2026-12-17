/// Persists the session's tokens. The app uses `KeychainTokenStore`; tokens never go to UserDefaults or files.
protocol TokenStore: Sendable {
    func load() throws -> AuthTokens?
    func save(_ tokens: AuthTokens) throws
    func clear() throws
}
