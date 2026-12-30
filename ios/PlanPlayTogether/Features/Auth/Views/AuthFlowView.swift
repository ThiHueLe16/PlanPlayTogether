import SwiftUI

/// Hosts the sign-in steps (login → code) and signs in with a magic link when the app is opened with one.
struct AuthFlowView: View {
    @State private var login: LoginViewModel
    @State private var magicLink: MagicLinkViewModel
    /// A sign-in link the app was opened with; taken (set back to `nil`) as soon as it is handled.
    @Binding var magicLinkToken: String?

    private let repository: any AuthRepository
    private let onSignedIn: @MainActor (SignInResult) async -> Void

    init(
        repository: any AuthRepository,
        magicLinkToken: Binding<String?>,
        onSignedIn: @escaping @MainActor (SignInResult) async -> Void
    ) {
        self.repository = repository
        self.onSignedIn = onSignedIn
        _magicLinkToken = magicLinkToken
        _login = State(initialValue: LoginViewModel(repository: repository))
        _magicLink = State(initialValue: MagicLinkViewModel(repository: repository, onSignedIn: onSignedIn))
    }

    var body: some View {
        NavigationStack {
            LoginView(viewModel: login)
                .navigationDestination(item: $login.pendingSignIn) { pending in
                    OtpVerifyView(viewModel: OtpVerifyViewModel(
                        pending: pending, repository: repository, onSignedIn: onSignedIn))
                }
        }
        .sheet(isPresented: showsMagicLink) {
            MagicLinkSheet(viewModel: magicLink)
        }
        .onChange(of: magicLinkToken, initial: true) { _, token in
            guard let token else { return }
            magicLinkToken = nil
            Task { await magicLink.open(token: token) }
        }
    }

    private var showsMagicLink: Binding<Bool> {
        Binding(
            get: { magicLink.state != .idle },
            set: { isShown in if !isShown { magicLink.dismiss() } })
    }
}

#Preview("Login") {
    AuthFlowView(repository: PreviewAuthRepository(), magicLinkToken: .constant(nil), onSignedIn: { _ in })
}

#Preview("Opened with a magic link") {
    AuthFlowView(repository: PreviewAuthRepository(), magicLinkToken: .constant("preview-token"), onSignedIn: { _ in })
}
