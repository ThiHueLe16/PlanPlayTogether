import SwiftUI

/// Stands in for the plans home until the Plans feature replaces it; offers sign-out meanwhile.
struct HomePlaceholderView: View {
    let onSignOut: @MainActor () async -> Void
    @State private var isConfirmingSignOut = false

    var body: some View {
        ContentUnavailableView {
            Label("Your plans", systemImage: "map")
        } description: {
            Text("Plans arrive with the next feature.")
        } actions: {
            Button("Sign out") { isConfirmingSignOut = true }
        }
        .confirmationDialog("Sign out?", isPresented: $isConfirmingSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { Task { await onSignOut() } }
        } message: {
            Text("You'll need a new code to sign in again on this device.")
        }
    }
}

#Preview {
    HomePlaceholderView(onSignOut: {})
}
