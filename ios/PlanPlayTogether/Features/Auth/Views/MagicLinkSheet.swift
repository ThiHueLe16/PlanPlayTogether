import SwiftUI

/// Shown while a sign-in link is checked, or why it didn't work.
struct MagicLinkSheet: View {
    let viewModel: MagicLinkViewModel

    var body: some View {
        Group {
            switch viewModel.state {
            case .idle, .verifying:
                VStack(spacing: 16) {
                    ProgressView()
                    Text("Signing you in…")
                        .foregroundStyle(.secondary)
                }
            case .failed(let message):
                ContentUnavailableView {
                    Label("Couldn't sign in", systemImage: "link.badge.plus")
                } description: {
                    Text(message)
                } actions: {
                    Button("OK") { viewModel.dismiss() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding()
        .presentationDetents([.medium])
        .interactiveDismissDisabled(viewModel.state == .verifying)
    }
}

#Preview("Signing in") {
    MagicLinkSheet(viewModel: MagicLinkViewModel(repository: PreviewAuthRepository(), onSignedIn: { _ in }))
}

#Preview("Failed") {
    let viewModel = MagicLinkViewModel(repository: FailingPreviewAuthRepository(), onSignedIn: { _ in })
    return MagicLinkSheet(viewModel: viewModel)
        .task { await viewModel.open(token: "used") }
}
