import Foundation
import Testing
@testable import PlanPlayTogether

/// The wire format of the auth and profile calls (contract §3, §4).
struct LiveAuthRepositoryTests {
    private static let baseURL = URL(string: "http://localhost:8080/api/v1")!
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let authAnswer = #"{"accessToken":"access-9","refreshToken":"refresh-9","expiresIn":900,"user":{"id":"u-1","email":"anna@mail.com","profileComplete":false},"isNewUser":true}"#

    private func api(_ transport: ScriptedTransport, tokens: AuthTokens? = nil) -> APIClient {
        let session = AuthSession(store: InMemoryTokenStore(tokens), baseURL: Self.baseURL, transport: transport)
        return APIClient(baseURL: Self.baseURL, transport: transport, session: session)
    }

    private static func json(_ request: URLRequest) -> [String: Any]? {
        request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    @Test func requestsACodeWithTheNormalizedIdentifierAndNoToken() async throws {
        let transport = ScriptedTransport {
            ScriptedTransport.reply(202, #"{"challengeId":"c-1","expiresAt":"2027-01-15T10:10:00Z"}"#, for: $0)
        }
        let repository = LiveAuthRepository(api: api(transport))

        let challenge = try await repository.requestCode(try #require(SignInIdentifier(" Anna@Mail.com", channel: .email)))

        #expect(challenge.challengeId == "c-1")
        let request = try #require(transport.requests(to: "/auth/otp/request").first)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(Self.json(request)?["channel"] as? String == "EMAIL")
        #expect(Self.json(request)?["identifier"] as? String == "anna@mail.com")
    }

    @Test func verifyingACodeTurnsTheAnswerIntoTokensAndAProfile() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(200, Self.authAnswer, for: $0) }
        let repository = LiveAuthRepository(api: api(transport), now: { Self.now })

        let result = try await repository.verifyCode("481902", challengeId: "c-1")

        #expect(result.tokens == AuthTokens(
            accessToken: "access-9", refreshToken: "refresh-9", accessTokenExpiresAt: Self.now.addingTimeInterval(900)))
        #expect(result.profile.profileComplete == false)
        #expect(result.isNewUser)
        let request = try #require(transport.requests(to: "/auth/otp/verify").first)
        #expect(Self.json(request)?["code"] as? String == "481902")
        #expect(Self.json(request)?["challengeId"] as? String == "c-1")
        #expect(!String(describing: result).contains("access-9"))
    }

    @Test func verifiesMagicLinks() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(200, Self.authAnswer, for: $0) }

        _ = try await LiveAuthRepository(api: api(transport)).verifyMagicLink(token: "link-token")

        let request = try #require(transport.requests(to: "/auth/magic-link/verify").first)
        #expect(Self.json(request)?["token"] as? String == "link-token")
    }

    @Test func logoutSendsTheRefreshTokenAndIgnoresFailures() async throws {
        let transport = ScriptedTransport { _ in throw URLError(.notConnectedToInternet) }

        await LiveAuthRepository(api: api(transport)).logout(refreshToken: "refresh-1")

        let request = try #require(transport.requests(to: "/auth/logout").first)
        #expect(Self.json(request)?["refreshToken"] as? String == "refresh-1")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func profileUpdatesSendOnlyTheChangedFields() async throws {
        let tokens = AuthTokens(accessToken: "a", refreshToken: "r", accessTokenExpiresAt: .distantFuture)
        let transport = ScriptedTransport { request in
            if request.url!.path().hasSuffix("/handle-availability") {
                return ScriptedTransport.reply(200, #"{"handle":"anna_s","available":true}"#, for: request)
            }
            return ScriptedTransport.reply(
                200, #"{"id":"u-1","handle":"anna_s","displayName":"Anna","profileComplete":true}"#, for: request)
        }
        let repository = LiveProfileSetupRepository(api: api(transport, tokens: tokens))

        _ = try await repository.saveNames(handle: "anna_s", displayName: "Anna")
        _ = try await repository.setAvatar(mediaId: "m-1")
        _ = try await repository.checkHandle("anna_s")

        let patches = transport.requests(to: "/users/me").filter { $0.httpMethod == "PATCH" }
        #expect(patches.count == 2)
        #expect(Self.json(patches[0]).map { Set($0.keys) } == ["handle", "displayName"])
        #expect(Self.json(patches[1]).map { Set($0.keys) } == ["avatarMediaId"])
        let check = try #require(transport.requests(to: "/users/handle-availability").first)
        #expect(check.url?.query() == "handle=anna_s")
    }
}
