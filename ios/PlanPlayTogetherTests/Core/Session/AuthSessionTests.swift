import Foundation
import Testing
@testable import PlanPlayTogether

/// Races and failures around refresh: sign-in/out during a refresh, cancellation, locked Keychain, failed writes.
struct AuthSessionTests {
    private struct Item: Decodable, Equatable, Sendable {
        let id: String
    }

    private static let baseURL = URL(string: "http://localhost:8080/api/v1")!
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let oldTokens = AuthTokens(
        accessToken: "access-1", refreshToken: "refresh-1", accessTokenExpiresAt: now.addingTimeInterval(600))
    private static let expiringTokens = AuthTokens(
        accessToken: "access-1", refreshToken: "refresh-1", accessTokenExpiresAt: now.addingTimeInterval(10))
    private static let newSignIn = AuthTokens(
        accessToken: "access-9", refreshToken: "refresh-9", accessTokenExpiresAt: now.addingTimeInterval(900))
    private static let refreshAnswer =
        #"{"accessToken":"access-2","refreshToken":"refresh-2","expiresIn":900,"user":{},"isNewUser":false}"#
    private static let ok = #"{"id":"ok"}"#

    private struct Harness {
        let session: AuthSession
        let api: APIClient
        let sessionEnded: CallCounter
    }

    private func harness(_ transport: ScriptedTransport, store: any TokenStore) -> Harness {
        let session = AuthSession(store: store, baseURL: Self.baseURL, transport: transport, now: { Self.now })
        let sessionEnded = CallCounter()
        let api = APIClient(
            baseURL: Self.baseURL, transport: transport, session: session,
            onSessionEnded: { sessionEnded.increment() })
        return Harness(session: session, api: api, sessionEnded: sessionEnded)
    }

    private static func isRefresh(_ request: URLRequest) -> Bool {
        request.url!.path().hasSuffix("/auth/refresh")
    }

    private static func bearer(_ request: URLRequest) -> String? {
        request.value(forHTTPHeaderField: "Authorization")
    }

    /// Refresh waits at `gate`; `access-1` is expired; any other token works.
    private static func expiredThenGatedRefresh(_ gate: Gate) -> ScriptedTransport {
        ScriptedTransport { request in
            if isRefresh(request) {
                await gate.pass()
                return ScriptedTransport.reply(200, refreshAnswer, for: request)
            }
            if bearer(request) == "Bearer access-1" {
                return ScriptedTransport.reply(401, ScriptedTransport.errorBody("TOKEN_EXPIRED"), for: request)
            }
            return ScriptedTransport.reply(200, ok, for: request)
        }
    }

    // MARK: Sign-in state changing during a refresh

    @Test func signingOutDuringARefreshNeverBringsTheTokensBack() async throws {
        let gate = Gate()
        let store = InMemoryTokenStore(Self.oldTokens)
        let h = harness(Self.expiredThenGatedRefresh(gate), store: store)

        let request = Task { try await h.api.send(Endpoint<Item>(.get, "/plans")) }
        await gate.waitUntilReached()
        await h.session.signOut()
        gate.open()

        await #expect(throws: APIError.sessionChanged) { try await request.value }
        #expect(store.load() == nil)
        #expect(try await h.session.restore() == false)
    }

    @Test func signingInDuringARefreshKeepsTheNewSessionAndDropsTheOldRequest() async throws {
        let gate = Gate()
        let store = InMemoryTokenStore(Self.oldTokens)
        let transport = Self.expiredThenGatedRefresh(gate)
        let h = harness(transport, store: store)

        let request = Task { try await h.api.send(Endpoint<Item>(.get, "/plans")) }
        await gate.waitUntilReached()
        await h.session.signIn(Self.newSignIn)
        gate.open()

        // The old session's request is never re-sent with the new session's token.
        await #expect(throws: APIError.sessionChanged) { try await request.value }
        #expect(!transport.requests.contains { Self.bearer($0) == "Bearer access-9" })
        #expect(store.load() == Self.newSignIn)
        #expect(h.sessionEnded.value == 0)
    }

    @Test func aStaleUnauthenticatedNeitherEndsNorUsesANewerSession() async throws {
        let gate = Gate()
        let transport = ScriptedTransport { request in
            if Self.bearer(request) == "Bearer access-1" {
                await gate.pass()
                return ScriptedTransport.reply(401, ScriptedTransport.errorBody("UNAUTHENTICATED"), for: request)
            }
            return ScriptedTransport.reply(200, Self.ok, for: request)
        }
        let store = InMemoryTokenStore(Self.oldTokens)
        let h = harness(transport, store: store)

        let request = Task { try await h.api.send(Endpoint<Item>(.get, "/plans")) }
        await gate.waitUntilReached()
        await h.session.signIn(Self.newSignIn)
        gate.open()

        await #expect(throws: APIError.sessionChanged) { try await request.value }
        #expect(transport.requests.count == 1)
        #expect(store.load() == Self.newSignIn)
        #expect(h.sessionEnded.value == 0)
    }

    @Test func aCancelledCallerStillStoresTheRotatedTokens() async throws {
        let gate = Gate()
        let store = InMemoryTokenStore(Self.oldTokens)
        let h = harness(Self.expiredThenGatedRefresh(gate), store: store)

        let request = Task { try await h.api.send(Endpoint<Item>(.get, "/plans")) }
        await gate.waitUntilReached()
        request.cancel()
        gate.open()
        _ = await request.result

        let grant = try await h.session.accessToken()
        #expect(grant?.token == "access-2")
        #expect(store.load()?.refreshToken == "refresh-2")
    }

    // MARK: Refresh answers

    @Test func aSecondTokenExpiredIsReturnedWithoutAnotherRefresh() async throws {
        let transport = ScriptedTransport { request in
            if Self.isRefresh(request) {
                return ScriptedTransport.reply(200, Self.refreshAnswer, for: request)
            }
            return ScriptedTransport.reply(401, ScriptedTransport.errorBody("TOKEN_EXPIRED"), for: request)
        }
        let h = harness(transport, store: InMemoryTokenStore(Self.oldTokens))

        let error = await #expect(throws: APIError.self) { try await h.api.send(Endpoint<Item>(.get, "/plans")) }

        #expect(error?.code == .tokenExpired)
        #expect(transport.requests(to: "/auth/refresh").count == 1)
        #expect(transport.requests(to: "/plans").count == 2)
    }

    @Test func aFailingRefreshServerKeepsTheSession() async throws {
        let transport = ScriptedTransport { request in
            if Self.isRefresh(request) {
                return ScriptedTransport.reply(503, ScriptedTransport.errorBody("INTERNAL_ERROR"), for: request)
            }
            return ScriptedTransport.reply(401, ScriptedTransport.errorBody("TOKEN_EXPIRED"), for: request)
        }
        let store = InMemoryTokenStore(Self.oldTokens)
        let h = harness(transport, store: store)

        let error = await #expect(throws: APIError.self) { try await h.api.send(Endpoint<Item>(.get, "/plans")) }

        #expect(error?.serverError?.status == 503)
        #expect(store.load() == Self.oldTokens)
        #expect(h.sessionEnded.value == 0)
    }

    @Test func a401WithoutTheEnvelopeDoesNotEndTheSession() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(401, "", for: $0) }
        let store = InMemoryTokenStore(Self.oldTokens)
        let h = harness(transport, store: store)

        await #expect(throws: APIError.unexpectedStatus(401, traceId: nil)) {
            try await h.api.send(Endpoint<Item>(.get, "/plans"))
        }
        #expect(store.load() == Self.oldTokens)
        #expect(h.sessionEnded.value == 0)
    }

    @Test func aProactiveRefreshThatFailsOnTheNetworkUsesTheStillValidToken() async throws {
        let transport = ScriptedTransport { request in
            if Self.isRefresh(request) { throw URLError(.timedOut) }
            return ScriptedTransport.reply(200, Self.ok, for: request)
        }
        let h = harness(transport, store: InMemoryTokenStore(Self.expiringTokens))

        #expect(try await h.api.send(Endpoint<Item>(.get, "/plans")) == Item(id: "ok"))
        #expect(transport.requests(to: "/plans").first.map(Self.bearer) == "Bearer access-1")
    }

    @Test func theFallbackGrantBelongsToTheCurrentSession() async throws {
        let transport = ScriptedTransport { _ in throw URLError(.timedOut) }
        let h = harness(transport, store: InMemoryTokenStore(Self.expiringTokens))

        let fallback = try #require(try await h.session.accessToken())

        #expect(fallback.token == "access-1")
        // A grant tagged with any other generation could not end its own session.
        #expect(await h.session.endSession(ifCurrent: fallback))
    }

    @Test func signingInDuringAFailingProactiveRefreshNeverFallsBackToTheOldToken() async throws {
        let gate = Gate()
        let transport = ScriptedTransport { request in
            if Self.isRefresh(request) {
                await gate.pass()
                throw URLError(.timedOut)
            }
            return ScriptedTransport.reply(200, Self.ok, for: request)
        }
        let store = InMemoryTokenStore(Self.expiringTokens)
        let h = harness(transport, store: store)

        let request = Task { try await h.api.send(Endpoint<Item>(.get, "/plans")) }
        await gate.waitUntilReached()
        await h.session.signIn(Self.newSignIn)
        gate.open()

        await #expect(throws: APIError.sessionChanged) { try await request.value }
        #expect(transport.requests(to: "/plans").isEmpty)
        #expect(try await h.session.accessToken()?.token == "access-9")
        #expect(store.load() == Self.newSignIn)
    }

    @Test func signOutHandsBackTheDroppedRefreshToken() async throws {
        let h = harness(ScriptedTransport { ScriptedTransport.reply(200, Self.ok, for: $0) },
                        store: InMemoryTokenStore(Self.oldTokens))
        #expect(await h.session.signOut() == "refresh-1")
        #expect(await h.session.signOut() == nil)
    }

    @Test func signOutWithAnUnreadableKeychainHasNoTokenToRevoke() async throws {
        let store = FailingTokenStore(Self.oldTokens, failLoad: true)
        let h = harness(ScriptedTransport { ScriptedTransport.reply(200, Self.ok, for: $0) }, store: store)
        #expect(await h.session.signOut() == nil)
    }

    // MARK: Keychain failures

    @Test func aLockedKeychainIsNotASignOut() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(200, Self.ok, for: $0) }
        let store = FailingTokenStore(Self.oldTokens, failLoad: true)
        let h = harness(transport, store: store)

        await #expect(throws: APIError.sessionUnavailable) { try await h.api.send(Endpoint<Item>(.get, "/plans")) }
        #expect(h.sessionEnded.value == 0)
        #expect(store.stored == Self.oldTokens)
        #expect(transport.requests.isEmpty)

        store.setFailures(load: false, save: false)
        #expect(try await h.api.send(Endpoint<Item>(.get, "/plans")) == Item(id: "ok"))
    }

    @Test func aFailedKeychainWriteKeepsTheRotatedTokensAndRetriesTheWrite() async throws {
        let transport = ScriptedTransport { request in
            if Self.isRefresh(request) {
                return ScriptedTransport.reply(200, Self.refreshAnswer, for: request)
            }
            return ScriptedTransport.reply(200, Self.ok, for: request)
        }
        let store = FailingTokenStore(Self.expiringTokens)
        let h = harness(transport, store: store)
        _ = try await h.session.restore()
        store.setFailures(load: false, save: true)

        _ = try await h.api.send(Endpoint<Item>(.get, "/plans"))
        _ = try await h.api.send(Endpoint<Item>(.get, "/plans"))

        #expect(transport.requests(to: "/auth/refresh").count == 1)
        #expect(transport.requests(to: "/plans").map(Self.bearer) == ["Bearer access-2", "Bearer access-2"])
        #expect(store.stored?.refreshToken == "refresh-1")
        #expect(h.sessionEnded.value == 0)

        store.setFailures(load: false, save: false)
        _ = try await h.api.send(Endpoint<Item>(.get, "/plans"))
        #expect(store.stored?.refreshToken == "refresh-2")
    }
}
