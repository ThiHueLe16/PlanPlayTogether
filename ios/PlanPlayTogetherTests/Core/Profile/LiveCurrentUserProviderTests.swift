import Foundation
import Testing
@testable import PlanPlayTogether

struct LiveCurrentUserProviderTests {
    private static let baseURL = URL(string: "http://localhost:8080/api/v1")!
    private static let tokens = AuthTokens(accessToken: "a", refreshToken: "r", accessTokenExpiresAt: .distantFuture)
    private static let me = #"{"id":"u-1","handle":"anna_s","displayName":"Anna","profileComplete":true}"#

    private func provider(_ transport: ScriptedTransport) -> LiveCurrentUserProvider {
        let session = AuthSession(store: InMemoryTokenStore(Self.tokens), baseURL: Self.baseURL, transport: transport)
        return LiveCurrentUserProvider(api: APIClient(baseURL: Self.baseURL, transport: transport, session: session))
    }

    @Test func asksOnceAndRemembers() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(200, Self.me, for: $0) }
        let provider = provider(transport)

        #expect(try await provider.userId() == "u-1")
        #expect(try await provider.userId() == "u-1")

        #expect(transport.requests(to: "/users/me").count == 1)
    }

    @Test func asksAgainAfterSigningOut() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(200, Self.me, for: $0) }
        let provider = provider(transport)

        _ = try await provider.userId()
        await provider.reset()
        _ = try await provider.userId()

        #expect(transport.requests(to: "/users/me").count == 2)
    }

    @Test func anAnswerForThePreviousUserIsDropped() async throws {
        let gate = Gate()
        let transport = ScriptedTransport { request in
            await gate.pass()
            return ScriptedTransport.reply(200, Self.me, for: request)
        }
        let provider = provider(transport)

        let first = Task { try await provider.userId() }
        await gate.waitUntilReached()
        await provider.reset()
        gate.open()

        await #expect(throws: APIError.sessionChanged) { try await first.value }
    }

    @Test func aFailureIsNotRemembered() async throws {
        let calls = CallCounter()
        let transport = ScriptedTransport { request in
            calls.increment()
            if calls.value == 1 { throw URLError(.timedOut) }
            return ScriptedTransport.reply(200, Self.me, for: request)
        }
        let provider = provider(transport)

        await #expect(throws: APIError.self) { try await provider.userId() }
        #expect(try await provider.userId() == "u-1")
    }
}
