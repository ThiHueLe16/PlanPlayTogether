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
    /// Tears down what belongs to the signed-in user (the realtime socket) whenever the app moves to signed out.
    @ObservationIgnored private let onSignedOut: @Sendable () async -> Void

    init(session: AuthSession, onSignedOut: @escaping @Sendable () async -> Void = {}) {
        self.session = session
        self.onSignedOut = onSignedOut
    }

    /// Restores the session on launch. If the Keychain can't be read yet it stays `.launching`; call again when
    /// protected data becomes available or the app becomes active.
    func start() async {
        guard root == .launching else { return }
        do {
            let hasSession = try await session.restore()
            guard root == .launching else { return }
            root = hasSession ? .signedIn : .signedOut
        } catch {
            // `.sessionUnavailable`: not signed out, just not readable yet.
        }
    }

    /// Called by the Auth feature after a successful verify.
    func didSignIn(_ tokens: AuthTokens, profileComplete: Bool) async {
        await session.signIn(tokens)
        root = profileComplete ? .signedIn : .needsProfile
    }

    func didCompleteProfile() {
        guard root == .needsProfile else { return }
        root = .signedIn
    }

    /// The user signs out (the Auth feature also tells the server via `POST /auth/logout`).
    func signOut() async {
        await session.signOut()
        root = .signedOut
        await onSignedOut()
    }

    /// The server ended the session (`APIClient.onSessionEnded`); `AuthSession` already dropped the tokens.
    /// Checked again here: the signal may arrive after the user already signed in anew.
    func sessionEnded() async {
        if (try? await session.restore()) == false {
            root = .signedOut
            await onSignedOut()
        }
    }
}
