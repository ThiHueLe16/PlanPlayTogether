import Foundation

/// The one owner of the session's tokens: sign-in, sign-out, handing out access tokens, and refreshing them.
///
/// Refresh tokens are single-use (contract §3): presenting one that was already rotated ends the whole session.
/// So the tokens are written only here, a refresh runs at most once at a time, and callers that hit an expired
/// token while a refresh runs wait for it. Every sign-in and sign-out starts a new `generation`; a refresh or a
/// `401` that belongs to an older generation never touches the newer session.
actor AuthSession {
    typealias RefreshCall = @Sendable (_ refreshToken: String) async throws(APIError) -> AuthTokens

    /// Refresh proactively when the access token expires within this many seconds.
    static let expiryLeeway: TimeInterval = 30

    private enum Outcome: Sendable {
        case refreshed
        /// Signed in or out while the refresh ran; its answer was discarded.
        case superseded
        case failed(APIError)
    }

    private let store: any TokenStore
    private let refreshCall: RefreshCall
    private let now: @Sendable () -> Date

    /// The tokens in use; the Keychain is a copy (written whenever they change, retried if that failed).
    private var tokens: AuthTokens?
    private var isLoaded = false
    private var needsPersisting = false
    private var generation = 0
    private var inFlight: Task<Outcome, Never>?

    init(store: any TokenStore, now: @escaping @Sendable () -> Date = Date.init, refreshCall: @escaping RefreshCall) {
        self.store = store
        self.now = now
        self.refreshCall = refreshCall
    }

    /// Refreshes through `POST /auth/refresh` on `baseURL`.
    init(
        store: any TokenStore, baseURL: URL, transport: any HTTPTransport,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        let call = TokenRefreshCall(factory: RequestFactory(baseURL: baseURL), transport: transport, now: now)
        self.init(store: store, now: now) { refreshToken throws(APIError) in try await call(refreshToken) }
    }

    // MARK: Sign-in state

    /// Whether a stored session exists. Throws `.sessionUnavailable` while the Keychain can't be read (that is
    /// *not* signed out: ask again when protected data becomes available).
    func restore() throws(APIError) -> Bool {
        try loadIfNeeded()
        return tokens != nil
    }

    func signIn(_ newTokens: AuthTokens) {
        startGeneration(with: newTokens)
    }

    /// Ends the session on this device and returns its refresh token, so the caller can revoke it on the server
    /// (`POST /auth/logout`); `nil` when there was no session (or the Keychain could not be read).
    @discardableResult
    func signOut() -> String? {
        try? loadIfNeeded()
        let refreshToken = tokens?.refreshToken
        startGeneration(with: nil)
        return refreshToken
    }

    /// Ends the session only if `grant` belongs to it; a stale `401` from before a new sign-in returns `false`.
    func endSession(ifCurrent grant: AccessGrant) -> Bool {
        guard grant.generation == generation, tokens != nil else { return false }
        signOut()
        return true
    }

    // MARK: Access tokens

    /// The token to send now, refreshed first if it is about to expire; `nil` when signed out.
    ///
    /// A grant never crosses sessions: if the user signs out or in while the caller waits, it gets
    /// `.sessionChanged` instead of the next session's token.
    func accessToken() async throws(APIError) -> AccessGrant? {
        try loadIfNeeded()
        let callerGeneration = generation
        if let inFlight {
            return try await outcome(of: inFlight, for: callerGeneration)
        }
        guard let tokens else { return nil }
        let remaining = tokens.accessTokenExpiresAt.timeIntervalSince(now())
        if remaining > Self.expiryLeeway {
            return currentGrant
        }
        do {
            return try await refresh(tokens, for: callerGeneration)
        } catch let error where remaining > 0 && error.isTransient {
            // Only the early refresh failed; the token still works for a little while — if it is still this session's.
            guard generation == callerGeneration else { throw .sessionChanged }
            return AccessGrant(token: tokens.accessToken, generation: callerGeneration)
        }
    }

    /// The server rejected `rejected` as expired: a newer token of the same session, refreshing only if nobody did
    /// yet. Throws `.sessionChanged` when `rejected` belongs to an earlier sign-in.
    func accessToken(replacing rejected: AccessGrant) async throws(APIError) -> AccessGrant? {
        try loadIfNeeded()
        guard rejected.generation == generation else { throw .sessionChanged }
        if let inFlight {
            return try await outcome(of: inFlight, for: rejected.generation)
        }
        guard let tokens else { return nil }
        if rejected.token != tokens.accessToken {
            return currentGrant
        }
        return try await refresh(tokens, for: rejected.generation)
    }

    // MARK: Refresh

    private func refresh(_ tokens: AuthTokens, for callerGeneration: Int) async throws(APIError) -> AccessGrant? {
        let startedIn = generation
        let refreshCall = refreshCall
        // Unstructured, and it stores the result itself: a cancelled caller must not lose a token the server
        // already rotated.
        let task = Task<Outcome, Never> {
            let result: Result<AuthTokens, APIError>
            do throws(APIError) {
                result = .success(try await refreshCall(tokens.refreshToken))
            } catch {
                result = .failure(error)
            }
            return self.complete(result, startedIn: startedIn)
        }
        inFlight = task
        return try await outcome(of: task, for: callerGeneration)
    }

    private func complete(_ result: Result<AuthTokens, APIError>, startedIn: Int) -> Outcome {
        guard startedIn == generation else { return .superseded }
        inFlight = nil
        switch result {
        case .success(let fresh):
            tokens = fresh
            persist()
            return .refreshed
        case .failure(let error) where error.serverError?.status == 401:
            signOut()
            return .failed(.sessionEnded)
        case .failure(let error):
            return .failed(error)
        }
    }

    private func outcome(
        of task: Task<Outcome, Never>, for callerGeneration: Int
    ) async throws(APIError) -> AccessGrant? {
        switch await task.value {
        case .refreshed, .superseded:
            guard generation == callerGeneration else { throw .sessionChanged }
            return currentGrant
        case .failed(let error):
            throw error
        }
    }

    // MARK: Storage

    private var currentGrant: AccessGrant? {
        tokens.map { AccessGrant(token: $0.accessToken, generation: generation) }
    }

    private func startGeneration(with newTokens: AuthTokens?) {
        generation += 1
        inFlight = nil
        tokens = newTokens
        isLoaded = true
        if newTokens == nil {
            needsPersisting = false
            try? store.clear()
        } else {
            persist()
        }
    }

    private func loadIfNeeded() throws(APIError) {
        if isLoaded {
            if needsPersisting { persist() }
            return
        }
        do {
            tokens = try store.load()
        } catch {
            throw .sessionUnavailable
        }
        isLoaded = true
    }

    /// A failed Keychain write keeps the tokens in memory and is retried on the next access, so a rotated
    /// refresh token is never thrown away.
    private func persist() {
        guard let tokens else { return }
        do {
            try store.save(tokens)
            needsPersisting = false
        } catch {
            needsPersisting = true
        }
    }
}
