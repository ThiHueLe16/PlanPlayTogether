import SwiftUI

@main
struct PlanPlayTogetherApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var container: DependencyContainer

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-sample-data") {
            _container = State(initialValue: .sampleData())
            return
        }
        #endif
        // A missing or malformed URL is a build-configuration bug, so fail loudly at launch.
        let config: AppConfig
        do {
            config = try AppConfig(bundle: .main)
        } catch {
            fatalError("Invalid app configuration: \(error)")
        }
        _container = State(initialValue: DependencyContainer(config: config))
    }

    var body: some Scene {
        WindowGroup {
            RootView(container: container, router: appDelegate.router, chatOnScreen: appDelegate.chatOnScreen)
                .task { appDelegate.connect(container.pushRegistrar) }
        }
    }
}
