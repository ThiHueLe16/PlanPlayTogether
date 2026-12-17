import Observation

/// Signs in with the link from the email, when the app is opened with it.
@MainActor
@Observable
final class MagicLinkViewModel {
    enum State: Hashable, Sendable {
        case idle
        case verifying
        case failed(String)
    }

    private(set) var state: State = .idle

    @ObservationIgnored private let repository: any AuthRepository
    @ObservationIgnored private let onSignedIn: @MainActor (SignInResult) async -> Void

    init(repository: any AuthRepository, onSignedIn: @escaping @MainActor (SignInResult) async -> Void) {
        self.repository = repository
        self.onSignedIn = onSignedIn
    }

    /// A link is single-use: a second tap while the first is still verifying is ignored.
    func open(token: String) async {
        guard state != .verifying else { return }
        state = .verifying
        do {
            let result = try await repository.verifyMagicLink(token: token)
            state = .idle
            await onSignedIn(result)
        } catch {
            switch error.code {
            case .otpExpired?:
                state = .failed(String(localized: "This sign-in link has expired or was already used. Ask for a new code."))
            case .otpInvalid?:
                state = .failed(String(localized: "This sign-in link isn't valid. Ask for a new code."))
            default:
                if let presentation = ErrorPresentation(error) {
                    state = .failed(presentation.message)
                } else {
                    state = .idle
                }
            }
        }
    }

    func dismiss() {
        if case .failed = state { state = .idle }
    }
}
