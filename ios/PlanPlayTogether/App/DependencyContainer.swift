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
    let settlementsRepository: any SettlementsRepository
    let notificationsRepository: any NotificationsRepository
    /// This device's push registration, in step with the iOS permission.
    let pushRegistrar: PushRegistrar
    let currentUser: LiveCurrentUserProvider
    /// Who I am, for the feature screens (the live provider, or a fixed one with sample data).
    let me: any CurrentUserProvider

    /// - Parameter sampleData: every feature answers from its fixtures instead of the server (debug builds only:
    ///   previews and UI tests).
    init(
        config: AppConfig,
        tokenStore: any TokenStore = KeychainTokenStore(),
        transport: any HTTPTransport = URLSessionTransport(),
        webSocketConnector: any WebSocketConnector = URLSessionWebSocketConnector(),
        notificationCenter: any NotificationCenterClient = SystemNotificationCenter(),
        remoteNotifications: any RemoteNotificationRegistration = SystemRemoteNotificationRegistration(),
        sampleData: Bool = false
    ) {
        #if DEBUG
        let useSampleData = sampleData
        #else
        let useSampleData = false   // sample data never ships
        #endif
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
        let profileSetupRepository: any ProfileSetupRepository = useSampleData
            ? PreviewProfileSetupRepository(profile: UserProfile(
                id: "u-anna", handle: "anna_s", displayName: "Anna", profileComplete: true))
            : LiveProfileSetupRepository(api: apiClient)
        let notificationsRepository: any NotificationsRepository = useSampleData
            ? PreviewNotificationsRepository()
            : LiveNotificationsRepository(api: apiClient)
        let pushRegistrar = PushRegistrar(
            repository: notificationsRepository, center: notificationCenter, remote: remoteNotifications)
        let coordinator = AppCoordinator(
            session: session,
            beforeSignOut: { await pushRegistrar.unregisterBeforeSignOut() },
            onSignedOut: {
                await webSocket.stop()
                await currentUser.reset()
                await pushRegistrar.signedOut()
            },
            revokeSession: { refreshToken in await authRepository.logout(refreshToken: refreshToken) },
            profileComplete: { try? await profileSetupRepository.loadProfile().profileComplete })
        coordinatorBox.value = coordinator
        self.config = config
        self.session = session
        self.coordinator = coordinator
        self.webSocket = webSocket
        self.notificationsRepository = notificationsRepository
        self.pushRegistrar = pushRegistrar
        self.apiClient = apiClient
        self.authRepository = authRepository
        self.profileSetupRepository = profileSetupRepository
        self.currentUser = currentUser
        if useSampleData {
            self.mediaUploader = PreviewMediaUploader()
            self.plansRepository = PreviewPlansRepository()
            self.invitesRepository = PreviewInvitesRepository()
            self.planSettingsRepository = PreviewPlanSettingsRepository()
            self.itineraryRepository = PreviewItineraryRepository()
            self.chatRepository = PreviewChatRepository()
            self.expensesRepository = PreviewExpensesRepository()
            self.settlementsRepository = PreviewSettlementsRepository()
            self.me = PreviewCurrentUserProvider()
        } else {
            self.mediaUploader = LiveMediaUploader(api: apiClient)
            self.plansRepository = LivePlansRepository(api: apiClient)
            self.invitesRepository = LiveInvitesRepository(api: apiClient)
            self.planSettingsRepository = LivePlanSettingsRepository(api: apiClient)
            self.itineraryRepository = LiveItineraryRepository(api: apiClient)
            self.chatRepository = LiveChatRepository(api: apiClient)
            self.expensesRepository = LiveExpensesRepository(api: apiClient)
            self.settlementsRepository = LiveSettlementsRepository(api: apiClient)
            self.me = currentUser
        }
    }

    /// What the plan screens need.
    var planScreenRepositories: PlanScreenRepositories {
        PlanScreenRepositories(
            plans: plansRepository, invites: invitesRepository, settings: planSettingsRepository,
            uploader: mediaUploader, realtime: webSocket, currentUser: me)
    }

    /// What the itinerary screens need.
    var itineraryServices: ItineraryServices {
        ItineraryServices(
            repository: itineraryRepository, realtime: webSocket, currentUser: me, uploader: mediaUploader)
    }

    /// What the expense screens need.
    var expenseServices: ExpenseServices {
        ExpenseServices(
            repository: expensesRepository, realtime: webSocket, currentUser: me, uploader: mediaUploader)
    }

    /// What the payment screens need.
    var settlementServices: SettlementServices {
        SettlementServices(
            repository: settlementsRepository, realtime: webSocket, currentUser: me, uploader: mediaUploader)
    }

    /// What the chat screen needs.
    var chatServices: ChatServices {
        ChatServices(repository: chatRepository, realtime: webSocket, currentUser: me, uploader: mediaUploader)
    }

    /// Offline container for SwiftUI previews: nothing persists, nothing reaches a server.
    static func preview(tokens: AuthTokens? = nil) -> DependencyContainer {
        DependencyContainer(
            config: AppConfig(
                apiBaseURL: URL(string: "http://localhost:8080/api/v1")!,
                webSocketURL: URL(string: "ws://localhost:8080/ws")!),
            tokenStore: InMemoryTokenStore(tokens),
            transport: OfflineTransport(),
            webSocketConnector: OfflineWebSocketConnector(),
            notificationCenter: PreviewNotificationCenter(),
            remoteNotifications: NoRemoteNotificationRegistration())
    }

    #if DEBUG
    /// Signed in, with every feature on its sample data: for UI tests (`-sample-data` launch argument).
    static func sampleData() -> DependencyContainer {
        DependencyContainer(
            config: AppConfig(
                apiBaseURL: URL(string: "http://localhost:8080/api/v1")!,
                webSocketURL: URL(string: "ws://localhost:8080/ws")!),
            tokenStore: InMemoryTokenStore(AuthTokens(
                accessToken: "sample", refreshToken: "sample", accessTokenExpiresAt: .distantFuture)),
            transport: OfflineTransport(),
            webSocketConnector: OfflineWebSocketConnector(),
            notificationCenter: PreviewNotificationCenter(
                ProcessInfo.processInfo.arguments.contains("-notifications-not-determined") ? .notDetermined : .allowed),
            remoteNotifications: NoRemoteNotificationRegistration(),
            sampleData: true)
    }
    #endif
}
