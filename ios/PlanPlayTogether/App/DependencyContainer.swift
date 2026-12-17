import Foundation

/// The composition root: builds the shared services once and hands features what they need.
/// Feature repositories (`LiveXxxRepository`) are created here so Views and ViewModels only see protocols.
@MainActor
final class DependencyContainer {
    let config: AppConfig
    let session: AuthSession
    let coordinator: AppCoordinator
    let apiClient: APIClient

    init(
        config: AppConfig,
        tokenStore: any TokenStore = KeychainTokenStore(),
        transport: any HTTPTransport = URLSessionTransport()
    ) {
        let session = AuthSession(store: tokenStore, baseURL: config.apiBaseURL, transport: transport)
        let coordinator = AppCoordinator(session: session)
        self.config = config
        self.session = session
        self.coordinator = coordinator
        self.apiClient = APIClient(
            baseURL: config.apiBaseURL, transport: transport, session: session,
            onSessionEnded: { await coordinator.sessionEnded() })
    }

    /// Offline container for SwiftUI previews: nothing persists, nothing reaches a server.
    static func preview(tokens: AuthTokens? = nil) -> DependencyContainer {
        DependencyContainer(
            config: AppConfig(
                apiBaseURL: URL(string: "http://localhost:8080/api/v1")!,
                webSocketURL: URL(string: "ws://localhost:8080/ws")!),
            tokenStore: InMemoryTokenStore(tokens),
            transport: OfflineTransport())
    }
}
