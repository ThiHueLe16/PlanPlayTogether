import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct AppCoordinatorTests {
    private let tokens = AuthTokens(accessToken: "a", refreshToken: "r", accessTokenExpiresAt: .distantFuture)

    private func makeCoordinator(_ store: any TokenStore) -> AppCoordinator {
        AppCoordinator(session: AuthSession(store: store) { _ throws(APIError) in throw .sessionEnded })
    }

    @Test func startsSignedOutWithoutStoredTokens() async {
        let coordinator = makeCoordinator(InMemoryTokenStore())
        #expect(coordinator.root == .launching)
        await coordinator.start()
        #expect(coordinator.root == .signedOut)
    }

    @Test func restoresAStoredSession() async {
        let coordinator = makeCoordinator(InMemoryTokenStore(tokens))
        await coordinator.start()
        #expect(coordinator.root == .signedIn)
    }

    @Test func aNewUserSetsUpTheProfileFirst() async {
        let store = InMemoryTokenStore()
        let coordinator = makeCoordinator(store)
        await coordinator.start()

        await coordinator.didSignIn(tokens, profileComplete: false)
        #expect(coordinator.root == .needsProfile)
        #expect(store.load() == tokens)

        coordinator.didCompleteProfile()
        #expect(coordinator.root == .signedIn)
    }

    @Test func signingOutClearsTheTokens() async {
        let store = InMemoryTokenStore(tokens)
        let coordinator = makeCoordinator(store)
        await coordinator.start()

        await coordinator.signOut()

        #expect(coordinator.root == .signedOut)
        #expect(store.load() == nil)
    }

    @Test func signingOutOrLosingTheSessionTearsDownTheUsersConnections() async {
        let signedOut = CallCounter()
        let store = InMemoryTokenStore(tokens)
        let session = AuthSession(store: store) { _ throws(APIError) in throw .sessionEnded }
        let coordinator = AppCoordinator(session: session, onSignedOut: { signedOut.increment() })
        await coordinator.start()

        await coordinator.signOut()
        #expect(signedOut.value == 1)

        await coordinator.didSignIn(tokens, profileComplete: true)
        await session.signOut()
        await coordinator.sessionEnded()
        #expect(signedOut.value == 2)
        #expect(coordinator.root == .signedOut)
    }

    @Test func aLockedKeychainKeepsLaunchingUntilItCanBeRead() async {
        let store = FailingTokenStore(tokens, failLoad: true)
        let coordinator = makeCoordinator(store)

        await coordinator.start()
        #expect(coordinator.root == .launching)

        store.setFailures(load: false, save: false)
        await coordinator.start()
        #expect(coordinator.root == .signedIn)
    }

    @Test func aLateSessionEndedSignalDoesNotSignOutANewSession() async {
        let coordinator = makeCoordinator(InMemoryTokenStore())
        await coordinator.start()
        await coordinator.didSignIn(tokens, profileComplete: true)

        await coordinator.sessionEnded()

        #expect(coordinator.root == .signedIn)
    }

    @Test func theAPIClientEndsTheSessionThroughTheCoordinator() async throws {
        let transport = ScriptedTransport {
            ScriptedTransport.reply(401, ScriptedTransport.errorBody("UNAUTHENTICATED"), for: $0)
        }
        let container = DependencyContainer(
            config: AppConfig(apiBaseURL: URL(string: "http://localhost:8080/api/v1")!,
                              webSocketURL: URL(string: "ws://localhost:8080/ws")!),
            tokenStore: InMemoryTokenStore(tokens), transport: transport)
        await container.coordinator.start()

        await #expect(throws: APIError.sessionEnded) {
            try await container.apiClient.send(Endpoint<EmptyResponse>(.get, "/users/me"))
        }
        #expect(container.coordinator.root == .signedOut)
    }
}
