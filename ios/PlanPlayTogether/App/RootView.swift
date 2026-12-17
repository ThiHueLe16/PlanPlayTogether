import SwiftUI
import UIKit

/// Switches the whole screen on the coordinator's root state.
struct RootView: View {
    let container: DependencyContainer

    @Environment(\.scenePhase) private var scenePhase
    /// The last lifecycle step; each new one waits for it, so a quick background → active can't run out of order.
    @State private var lifecycle: Task<Void, Never>?

    var body: some View {
        Group {
            switch container.coordinator.root {
            case .launching:
                LaunchView()
            // The Auth feature (sign-in, profile setup) and the plans home replace these placeholders.
            case .signedOut:
                ContentUnavailableView("Sign in", systemImage: "person.crop.circle",
                                       description: Text("Sign-in arrives with the Auth feature."))
            case .needsProfile:
                ContentUnavailableView("Set up your profile", systemImage: "person.text.rectangle")
            case .signedIn:
                ContentUnavailableView("Your plans", systemImage: "map")
            }
        }
        .task { await container.coordinator.start() }
        // A launch before the first unlock can't read the Keychain yet: try again once it can.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
            Task { await container.coordinator.start() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                runInOrder {
                    await container.coordinator.start()
                    await container.webSocket.resume()
                }
            case .background:
                runInOrder { await container.webSocket.suspend() }
            default:
                break
            }
        }
    }
}

extension RootView {
    private func runInOrder(_ step: @escaping @MainActor () async -> Void) {
        let previous = lifecycle
        lifecycle = Task {
            await previous?.value
            await step()
        }
    }
}

#Preview("Signed out") {
    RootView(container: .preview())
}

#Preview("Signed in") {
    RootView(container: .preview(tokens: AuthTokens(
        accessToken: "preview", refreshToken: "preview", accessTokenExpiresAt: .distantFuture)))
}
