import SwiftUI

@main
struct PlanPlayTogetherApp: App {
    private let config: AppConfig

    init() {
        // A missing or malformed URL is a build-configuration bug, so fail loudly at launch.
        do {
            config = try AppConfig(bundle: .main)
        } catch {
            fatalError("Invalid app configuration: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            // Phase 4 replaces this with AppCoordinator-driven navigation.
            BootstrapView(config: config)
        }
    }
}
