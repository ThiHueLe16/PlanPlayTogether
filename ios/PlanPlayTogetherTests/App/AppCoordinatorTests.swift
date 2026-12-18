import os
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

    @Test func beforeSignOutStillHasTheSessionButALostSessionSkipsIt() async {
        let store = InMemoryTokenStore(tokens)
        let tokensBefore = OSAllocatedUnfairLock<[AuthTokens?]>(initialState: [])
        let session = AuthSession(store: store) { _ throws(APIError) in throw .sessionEnded }
        let coordinator = AppCoordinator(
            session: session, beforeSignOut: { tokensBefore.withLock { $0.append(store.load()) } })
        await coordinator.start()

        await coordinator.signOut()
        #expect(tokensBefore.withLock { $0 } == [tokens], "runs while the tokens are still there")
        #expect(store.load() == nil)

        await coordinator.didSignIn(tokens, profileComplete: true)
        await session.signOut()
        await coordinator.sessionEnded()
        #expect(tokensBefore.withLock { $0 }.count == 1, "the server ended it: nothing to tell it")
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
        // The launch's profile check (`/users/me`) succeeds; the next call finds the session revoked.
        let transport = ScriptedTransport { request in
            if request.url!.path().hasSuffix("/users/me") {
                return ScriptedTransport.reply(200, #"{"id":"u-1","profileComplete":true}"#, for: request)
            }
            return ScriptedTransport.reply(401, ScriptedTransport.errorBody("UNAUTHENTICATED"), for: request)
        }
        let container = DependencyContainer(
            config: AppConfig(apiBaseURL: URL(string: "http://localhost:8080/api/v1")!,
                              webSocketURL: URL(string: "ws://localhost:8080/ws")!),
            tokenStore: InMemoryTokenStore(tokens), transport: transport)
        await container.coordinator.start()
        await container.coordinator.profileCheck?.value
        #expect(container.coordinator.root == .signedIn)

        await #expect(throws: APIError.sessionEnded) {
            try await container.apiClient.send(Endpoint<EmptyResponse>(.get, "/plans"))
        }
        #expect(container.coordinator.root == .signedOut)
    }

    // MARK: Sign-out and restored profiles

    @Test func signingOutRevokesTheSessionAfterDroppingItLocally() async {
        let store = InMemoryTokenStore(tokens)
        let revoked = RevokedTokens()
        let coordinator = AppCoordinator(
            session: AuthSession(store: store) { _ throws(APIError) in throw .sessionEnded },
            revokeSession: { token in
                // The device is signed out before the server is asked.
                await revoked.add(token, storeWasEmpty: store.load() == nil)
            })
        await coordinator.start()

        await coordinator.signOut()

        #expect(await revoked.tokens == ["r"])
        #expect(await revoked.storeWasEmpty == [true])
        #expect(coordinator.root == .signedOut)
    }

    @Test func signingOutWithoutASessionRevokesNothing() async {
        let revoked = RevokedTokens()
        let coordinator = AppCoordinator(
            session: AuthSession(store: InMemoryTokenStore()) { _ throws(APIError) in throw .sessionEnded },
            revokeSession: { await revoked.add($0, storeWasEmpty: true) })
        await coordinator.start()

        await coordinator.signOut()

        #expect(await revoked.tokens.isEmpty)
    }

    @Test func aRestoredSessionWithAnUnfinishedProfileReturnsToSetup() async {
        let coordinator = AppCoordinator(
            session: AuthSession(store: InMemoryTokenStore(tokens)) { _ throws(APIError) in throw .sessionEnded },
            profileComplete: { false })

        await coordinator.start()
        await coordinator.profileCheck?.value

        #expect(coordinator.root == .needsProfile)
    }

    @Test func anUnknownProfileStateKeepsTheAppSignedIn() async {
        let coordinator = AppCoordinator(
            session: AuthSession(store: InMemoryTokenStore(tokens)) { _ throws(APIError) in throw .sessionEnded },
            profileComplete: { nil })

        await coordinator.start()
        await coordinator.profileCheck?.value

        #expect(coordinator.root == .signedIn)
    }

    @Test func aLateProfileAnswerDoesNotMoveASignedOutUser() async {
        let gate = Gate()
        let coordinator = AppCoordinator(
            session: AuthSession(store: InMemoryTokenStore(tokens)) { _ throws(APIError) in throw .sessionEnded },
            profileComplete: {
                await gate.pass()
                return false
            })

        await coordinator.start()
        await gate.waitUntilReached()
        await coordinator.signOut()
        gate.open()
        await coordinator.profileCheck?.value

        #expect(coordinator.root == .signedOut)
    }

    @Test func aLateProfileAnswerOfTheOldSessionDoesNotMoveANewSignIn() async {
        let gate = Gate()
        let coordinator = AppCoordinator(
            session: AuthSession(store: InMemoryTokenStore(tokens)) { _ throws(APIError) in throw .sessionEnded },
            profileComplete: {
                await gate.pass()
                return false // the old account's answer: an old access token still answers 200
            })

        await coordinator.start()
        await gate.waitUntilReached()
        await coordinator.signOut()
        await coordinator.didSignIn(tokens, profileComplete: true)
        gate.open()
        await coordinator.profileCheck?.value

        #expect(coordinator.root == .signedIn)
    }

    @Test func aSecondSuccessfulVerifyKeepsTheFirstSessionAndRevokesItself() async {
        let store = InMemoryTokenStore()
        let revoked = RevokedTokens()
        let coordinator = AppCoordinator(
            session: AuthSession(store: store) { _ throws(APIError) in throw .sessionEnded },
            revokeSession: { await revoked.add($0, storeWasEmpty: false) })
        await coordinator.start()
        let second = AuthTokens(accessToken: "a2", refreshToken: "r2", accessTokenExpiresAt: .distantFuture)

        await coordinator.didSignIn(tokens, profileComplete: true)
        await coordinator.didSignIn(second, profileComplete: false)

        #expect(store.load() == tokens)
        #expect(coordinator.root == .signedIn)
        #expect(await revoked.tokens == ["r2"])
    }
}

/// What `revokeSession` was called with.
private actor RevokedTokens {
    private(set) var tokens: [String] = []
    private(set) var storeWasEmpty: [Bool] = []

    func add(_ token: String, storeWasEmpty empty: Bool) {
        tokens.append(token)
        storeWasEmpty.append(empty)
    }
}
