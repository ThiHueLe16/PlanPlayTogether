import SwiftUI

/// Temporary launch screen for the Phase 1 skeleton: proves the app builds and reads its configuration.
/// Replaced by the AppCoordinator root in Phase 4.
struct BootstrapView: View {
    let config: AppConfig

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "map")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("PlanPlayTogether")
                .font(.largeTitle.bold())
            Text("Plan it. Live it. Split it.")
                .foregroundStyle(.secondary)
            Text(config.apiBaseURL.absoluteString)
                .font(.footnote.monospaced())
                .foregroundStyle(.tertiary)
                .padding(.top, 24)
        }
        .padding()
    }
}

#Preview {
    BootstrapView(config: AppConfig(
        apiBaseURL: URL(string: "http://localhost:8080/api/v1")!,
        webSocketURL: URL(string: "ws://localhost:8080/ws")!
    ))
}
