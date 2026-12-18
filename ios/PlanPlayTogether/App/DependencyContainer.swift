import Foundation

/// The composition root: builds the shared services once and hands features what they need.
/// Feature repositories (`LiveXxxRepository`) are created here so Views and ViewModels only see protocols.
@MainActor
final class DependencyContainer {
    let config: AppConfig
    let session: AuthSession
    let coordinator: AppCoordinator
    let apiClient: APIClient
    let webSocket: WebSocketClient
    let mediaUploader: any MediaUploader
    let authRepository: any AuthRepository
    let profileSetupRepository: any ProfileSetupRepository
    let plansRepository: any PlansRepository
    let invitesRepository: any InvitesRepository
    let planSettingsRepository: any PlanSettingsRepository
    let itineraryRepository: any ItineraryRepository
    let chatRepository: any ChatRepository
    let expensesRepository: any ExpensesRepository
    let currentUser: LiveCurrentUserProvider

    init(
        config: AppConfig,
        tokenStore: any TokenStore = KeychainTokenStore(),
        transport: any HTTPTransport = URLSessionTransport(),
        webSocketConnector: any WebSocketConnector = URLSessionWebSocketConnector()
    ) {
        let session = AuthSession(store: tokenStore, baseURL: config.apiBaseURL, transport: transport)
        // The coordinator, the socket and the API client call each other; the box breaks the init cycle.
        let coordinatorBox = WeakBox<AppCoordinator>()
        let webSocket = WebSocketClient(
            url: config.webSocketURL, session: session, connector: webSocketConnector,
            onSessionEnded: { await coordinatorBox.value?.sessionEnded() })
        let apiClient = APIClient(
            baseURL: config.apiBaseURL, transport: transport, session: session,
            onSessionEnded: { await coordinatorBox.value?.sessionEnded() })
        let currentUser = LiveCurrentUserProvider(api: apiClient)
        let authRepository = LiveAuthRepository(api: apiClient)
        let profileSetupRepository = LiveProfileSetupRepository(api: apiClient)
        let coordinator = AppCoordinator(
            session: session,
            onSignedOut: {
                await webSocket.stop()
                await currentUser.reset()
            },
            revokeSession: { refreshToken in await authRepository.logout(refreshToken: refreshToken) },
            profileComplete: { try? await profileSetupRepository.loadProfile().profileComplete })
        coordinatorBox.value = coordinator
        self.config = config
        self.session = session
        self.coordinator = coordinator
        self.webSocket = webSocket
        self.apiClient = apiClient
        self.mediaUploader = LiveMediaUploader(api: apiClient)
        self.authRepository = authRepository
        self.profileSetupRepository = profileSetupRepository
        self.plansRepository = LivePlansRepository(api: apiClient)
        self.invitesRepository = LiveInvitesRepository(api: apiClient)
        self.planSettingsRepository = LivePlanSettingsRepository(api: apiClient)
        self.itineraryRepository = LiveItineraryRepository(api: apiClient)
        self.chatRepository = LiveChatRepository(api: apiClient)
        self.expensesRepository = LiveExpensesRepository(api: apiClient)
        self.currentUser = currentUser
    }

    /// What the plan screens need.
    var planScreenRepositories: PlanScreenRepositories {
        PlanScreenRepositories(
            plans: plansRepository, invites: invitesRepository, settings: planSettingsRepository,
            uploader: mediaUploader)
    }

    /// What the itinerary screens need.
    var itineraryServices: ItineraryServices {
        ItineraryServices(
            repository: itineraryRepository, realtime: webSocket, currentUser: currentUser, uploader: mediaUploader)
    }

    /// What the expense screens need.
    var expenseServices: ExpenseServices {
        ExpenseServices(
            repository: expensesRepository, realtime: webSocket, currentUser: currentUser, uploader: mediaUploader)
    }

    /// What the chat screen needs.
    var chatServices: ChatServices {
        ChatServices(repository: chatRepository, realtime: webSocket, currentUser: currentUser, uploader: mediaUploader)
    }

    /// Offline container for SwiftUI previews: nothing persists, nothing reaches a server.
    static func preview(tokens: AuthTokens? = nil) -> DependencyContainer {
        DependencyContainer(
            config: AppConfig(
                apiBaseURL: URL(string: "http://localhost:8080/api/v1")!,
                webSocketURL: URL(string: "ws://localhost:8080/ws")!),
            tokenStore: InMemoryTokenStore(tokens),
            transport: OfflineTransport(),
            webSocketConnector: OfflineWebSocketConnector())
    }
}
