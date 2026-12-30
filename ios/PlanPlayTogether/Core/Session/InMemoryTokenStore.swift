import os

/// A `TokenStore` that forgets everything on exit: for tests and previews.
final class InMemoryTokenStore: TokenStore {
    private let tokens: OSAllocatedUnfairLock<AuthTokens?>

    init(_ tokens: AuthTokens? = nil) {
        self.tokens = OSAllocatedUnfairLock(initialState: tokens)
    }

    func load() -> AuthTokens? {
        tokens.withLock { $0 }
    }

    func save(_ tokens: AuthTokens) {
        self.tokens.withLock { $0 = tokens }
    }

    func clear() {
        tokens.withLock { $0 = nil }
    }
}
