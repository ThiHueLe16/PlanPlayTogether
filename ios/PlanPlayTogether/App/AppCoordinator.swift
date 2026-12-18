import Observation

/// Decides the app's root: launching, signed out, profile setup or the signed-in app.
@MainActor
@Observable
final class AppCoordinator {
    enum Root: Hashable, Sendable {
        /// Restoring the session; also while the Keychain is still locked (before the first unlock).
        case launching
        case signedOut
        /// Signed in for the first time: handle and display name are still missing (`profileComplete: false`).
        case needsProfile
        case signedIn
    }

    private(set) var root: Root = .launching

    @ObservationIgnored private let session: AuthSession
    /// Runs when the user signs out, while the session still works (unregistering this device's pushes).
    @ObservationIgnored private let beforeSignOut: @Sendable () async -> Void
    /// Tears down what belongs to the signed-in user (the realtime socket) whenever the app moves to signed out.
    @ObservationIgnored private let onSignedOut: @Sendable () async -> Void
    /// Revokes a signed-out session's refresh token on the server (`POST /auth/logout`, best effort).
    @ObservationIgnored private let revokeSession: @Sendable (_ refreshToken: String) async -> Void
    /// Whether the restored session's profile is set up; `nil` when that can't be told now (offline …).
    @ObservationIgnored private let profileComplete: @Sendable () async -> Bool?
    /// The check after a restored launch; kept so tests can wait for it.
    @ObservationIgnored private(set) var profileCheck: Task<Void, Never>?
    /// Bumped on every sign-in and sign-out: an answer that belongs to an earlier one is dropped (an old access
    /// token keeps working on the server for a while, so its `200` would not reveal that the session changed).
    @ObservationIgnored private var epoch = 0

    init(
        session: AuthSession,
        beforeSignOut: @escaping @Sendable () async -> Void = {},
        onSignedOut: @escaping @Sendable () async -> Void = {},
        revokeSession: @escaping @Sendable (_ refreshToken: String) async -> Void = { _ in },
        profileComplete: @escaping @Sendable () async -> Bool? = { nil }
    ) {
        self.session = session
        self.beforeSignOut = beforeSignOut
        self.onSignedOut = onSignedOut
        self.revokeSession = revokeSession
        self.profileComplete = profileComplete
    }

    /// Restores the session on launch. If the Keychain can't be read yet it stays `.launching`; call again when
    /// protected data becomes available or the app becomes active.
    func start() async {
        guard root == .launching else { return }
        do {
            let hasSession = try await session.restore()
            guard root == .launching else { return }
            root = hasSession ? .signedIn : .signedOut
            if hasSession {
                // Someone who quit during profile setup comes back to it. Not awaited: offline, this would hold
                // up the launch until the request times out.
                let started = epoch
                profileCheck = Task { await checkRestoredProfile(startedIn: started) }
            }
        } catch {
            // `.sessionUnavailable`: not signed out, just not readable yet.
        }
    }

    /// Called by the Auth feature after a successful verify.
    func didSignIn(_ tokens: AuthTokens, profileComplete: Bool) async {
        // A second verify that also succeeded (code and magic link both used): keep the first session, end this one.
        guard root == .signedOut else {
            await revokeSession(tokens.refreshToken)
            return
        }
        beginNewEpoch()
        await session.signIn(tokens)
        root = profileComplete ? .signedIn : .needsProfile
    }

    /// Only for the session it was started for: a sign-out or new sign-in meanwhile drops the answer.
    private func checkRestoredProfile(startedIn started: Int) async {
        let complete = await profileComplete()
        guard complete == false, started == epoch, root == .signedIn else { return }
        root = .needsProfile
    }

    private func beginNewEpoch() {
        epoch += 1
        profileCheck?.cancel()
    }

    func didCompleteProfile() {
        guard root == .needsProfile else { return }
        root = .signedIn
    }

    /// The user signs out: `beforeSignOut` gets a short moment with the session, then the tokens are dropped (this
    /// works offline too), then the server is told to end the session.
    func signOut() async {
        await beforeSignOut()
        beginNewEpoch()
        let refreshToken = await session.signOut()
        root = .signedOut
        await onSignedOut()
        if let refreshToken {
            await revokeSession(refreshToken)
        }
    }

    /// The server ended the session (`APIClient.onSessionEnded`); `AuthSession` already dropped the tokens.
    /// Checked again here: the signal may arrive after the user already signed in anew.
    func sessionEnded() async {
        if (try? await session.restore()) == false {
            beginNewEpoch()
            root = .signedOut
            await onSignedOut()
        }
    }
}
