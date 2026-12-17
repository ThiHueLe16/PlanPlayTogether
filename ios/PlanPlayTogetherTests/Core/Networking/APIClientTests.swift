import Foundation
import Testing
@testable import PlanPlayTogether

struct APIClientTests {
    private struct Item: Codable, Equatable, Sendable {
        let id: String
        let amount: Money
    }

    private static let baseURL = URL(string: "http://localhost:8080/api/v1")!
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let validTokens = AuthTokens(
        accessToken: "access-1", refreshToken: "refresh-1", accessTokenExpiresAt: now.addingTimeInterval(600))
    private static let refreshAnswer =
        #"{"accessToken":"access-2","refreshToken":"refresh-2","expiresIn":900,"user":{},"isNewUser":false}"#

    private func client(
        _ transport: ScriptedTransport, store: InMemoryTokenStore, sessionEnded: CallCounter = CallCounter()
    ) -> APIClient {
        let session = AuthSession(store: store, baseURL: Self.baseURL, transport: transport, now: { Self.now })
        return APIClient(
            baseURL: Self.baseURL, transport: transport, session: session,
            onSessionEnded: { sessionEnded.increment() })
    }

    // MARK: Requests

    @Test func sendsTheContractHeadersQueryAndJSONBody() async throws {
        let transport = ScriptedTransport { request in
            ScriptedTransport.reply(201, #"{"id":"e1","amount":{"amountMinor":1450,"currency":"EUR"}}"#, for: request)
        }
        let key = IdempotencyKey("key-1")
        let endpoint = Endpoint<Item>(
            .post, "/plans/p1/expenses", query: PageRequest(limit: 5).queryItems,
            body: Item(id: "draft", amount: Money(amountMinor: 1450, currency: "EUR")), idempotencyKey: key)

        let item = try await client(transport, store: InMemoryTokenStore(Self.validTokens)).send(endpoint)

        #expect(item == Item(id: "e1", amount: Money(amountMinor: 1450, currency: "EUR")))
        let request = try #require(transport.requests.first)
        #expect(request.url?.absoluteString == "http://localhost:8080/api/v1/plans/p1/expenses?limit=5")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == "key-1")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let body = try JSONDecoder().decode(Item.self, from: try #require(request.httpBody))
        #expect(body.amount.amountMinor == 1450)
    }

    @Test func publicEndpointsSendNoTokenEvenWhenSignedIn() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(204, for: $0) }
        let endpoint = Endpoint<EmptyResponse>(.post, "/auth/logout", requiresAuth: false)

        _ = try await client(transport, store: InMemoryTokenStore(Self.validTokens)).send(endpoint)

        #expect(transport.requests.first?.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func noContentAnswersDecodeAsEmptyResponse() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(204, for: $0) }
        let result = try await client(transport, store: InMemoryTokenStore(Self.validTokens))
            .send(Endpoint<EmptyResponse>(.delete, "/plans/p1/expenses/e1"))
        #expect(result == EmptyResponse())
    }

    // MARK: Errors

    @Test func mapsTheErrorEnvelopeWithRetryAfterAndFieldErrors() async throws {
        let transport = ScriptedTransport { request in
            ScriptedTransport.reply(
                429,
                #"{"code":"RATE_LIMITED","message":"Slow down","details":{"retryAfterSeconds":42,"fieldErrors":[{"field":"identifier","message":"bad"}]},"traceId":"abc"}"#,
                headers: ["Retry-After": "42"], for: request)
        }
        let error = await #expect(throws: APIError.self) {
            try await client(transport, store: InMemoryTokenStore(Self.validTokens)).send(Endpoint<Item>(.get, "/x"))
        }
        let server = try #require(error?.serverError)
        #expect(server.status == 429)
        #expect(server.code == .rateLimited)
        #expect(server.message == "Slow down")
        #expect(server.traceId == "abc")
        #expect(server.retryAfterSeconds == 42)
        #expect(server.details?["retryAfterSeconds"]?.int64Value == 42)
        #expect(server.fieldErrors == [APIFieldError(field: "identifier", message: "bad")])
        #expect(error?.isRetryable == true)
    }

    @Test func unknownCodesStillDecode() async throws {
        let transport = ScriptedTransport {
            ScriptedTransport.reply(409, ScriptedTransport.errorBody("SOMETHING_NEW"), for: $0)
        }
        let error = await #expect(throws: APIError.self) {
            try await client(transport, store: InMemoryTokenStore(Self.validTokens)).send(Endpoint<Item>(.get, "/x"))
        }
        #expect(error?.code == APIErrorCode(rawValue: "SOMETHING_NEW"))
    }

    @Test func anErrorWithoutEnvelopeKeepsStatusAndTraceHeader() async throws {
        let transport = ScriptedTransport {
            ScriptedTransport.reply(502, "<html>Bad gateway</html>", headers: ["X-Trace-Id": "edge-7"], for: $0)
        }
        await #expect(throws: APIError.unexpectedStatus(502, traceId: "edge-7")) {
            try await client(transport, store: InMemoryTokenStore(Self.validTokens)).send(Endpoint<Item>(.get, "/x"))
        }
    }

    @Test func aBodyOfTheWrongShapeIsADecodingError() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(200, #"{"id":1}"#, for: $0) }
        let error = await #expect(throws: APIError.self) {
            try await client(transport, store: InMemoryTokenStore(Self.validTokens)).send(Endpoint<Item>(.get, "/x"))
        }
        guard case .decoding = error else {
            Issue.record("Expected a decoding error, got \(String(describing: error))")
            return
        }
    }

    @Test func transportFailuresKeepTheirURLErrorCode() async throws {
        let transport = ScriptedTransport { _ in throw URLError(.notConnectedToInternet) }
        await #expect(throws: APIError.transport(.notConnectedToInternet)) {
            try await client(transport, store: InMemoryTokenStore(Self.validTokens)).send(Endpoint<Item>(.get, "/x"))
        }
    }

    // MARK: Session

    @Test func refreshesOnceOnTokenExpiredAndRetriesWithTheSameIdempotencyKey() async throws {
        let transport = ScriptedTransport { request in
            if request.url!.path().hasSuffix("/auth/refresh") {
                return ScriptedTransport.reply(200, Self.refreshAnswer, for: request)
            }
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1" {
                return ScriptedTransport.reply(401, ScriptedTransport.errorBody("TOKEN_EXPIRED"), for: request)
            }
            return ScriptedTransport.reply(201, #"{"id":"s1","amount":{"amountMinor":5,"currency":"EUR"}}"#, for: request)
        }
        let store = InMemoryTokenStore(Self.validTokens)
        let endpoint = Endpoint<Item>(.post, "/plans/p1/settlements", idempotencyKey: IdempotencyKey("same"))

        let item = try await client(transport, store: store).send(endpoint)

        #expect(item.id == "s1")
        let refresh = try #require(transport.requests(to: "/auth/refresh").first)
        #expect(refresh.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(String(data: refresh.httpBody ?? Data(), encoding: .utf8) == #"{"refreshToken":"refresh-1"}"#)
        let attempts = transport.requests(to: "/settlements")
        #expect(attempts.map { $0.value(forHTTPHeaderField: "Authorization") } == ["Bearer access-1", "Bearer access-2"])
        #expect(attempts.map { $0.value(forHTTPHeaderField: "Idempotency-Key") } == ["same", "same"])
        #expect(store.load() == AuthTokens(
            accessToken: "access-2", refreshToken: "refresh-2", accessTokenExpiresAt: Self.now.addingTimeInterval(900)))
    }

    @Test func concurrentExpiredRequestsShareOneRefresh() async throws {
        let transport = ScriptedTransport { request in
            if request.url!.path().hasSuffix("/auth/refresh") {
                try await Task.sleep(for: .milliseconds(100))
                return ScriptedTransport.reply(200, Self.refreshAnswer, for: request)
            }
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1" {
                return ScriptedTransport.reply(401, ScriptedTransport.errorBody("TOKEN_EXPIRED"), for: request)
            }
            return ScriptedTransport.reply(200, #"{"id":"ok","amount":{"amountMinor":0,"currency":"EUR"}}"#, for: request)
        }
        let api = client(transport, store: InMemoryTokenStore(Self.validTokens))

        let results = try await withThrowingTaskGroup(of: Item.self) { group in
            for index in 0..<5 {
                group.addTask { try await api.send(Endpoint<Item>(.get, "/plans/p\(index)")) }
            }
            return try await group.reduce(into: [Item]()) { $0.append($1) }
        }

        #expect(results.count == 5)
        #expect(transport.requests(to: "/auth/refresh").count == 1)
    }

    @Test func aRejectedRefreshEndsTheSession() async throws {
        let transport = ScriptedTransport { request in
            if request.url!.path().hasSuffix("/auth/refresh") {
                return ScriptedTransport.reply(401, ScriptedTransport.errorBody("UNAUTHENTICATED"), for: request)
            }
            return ScriptedTransport.reply(401, ScriptedTransport.errorBody("TOKEN_EXPIRED"), for: request)
        }
        let store = InMemoryTokenStore(Self.validTokens)
        let sessionEnded = CallCounter()

        await #expect(throws: APIError.sessionEnded) {
            try await client(transport, store: store, sessionEnded: sessionEnded).send(Endpoint<Item>(.get, "/x"))
        }
        #expect(store.load() == nil)
        #expect(sessionEnded.value == 1)
    }

    @Test func anInvalidTokenEndsTheSessionWithoutRefreshing() async throws {
        let transport = ScriptedTransport {
            ScriptedTransport.reply(401, ScriptedTransport.errorBody("UNAUTHENTICATED"), for: $0)
        }
        let sessionEnded = CallCounter()

        await #expect(throws: APIError.sessionEnded) {
            try await client(transport, store: InMemoryTokenStore(Self.validTokens), sessionEnded: sessionEnded)
                .send(Endpoint<Item>(.get, "/x"))
        }
        #expect(transport.requests(to: "/auth/refresh").isEmpty)
        #expect(sessionEnded.value == 1)
    }

    @Test func refreshesBeforeSendingWhenTheTokenIsAboutToExpire() async throws {
        let transport = ScriptedTransport { request in
            if request.url!.path().hasSuffix("/auth/refresh") {
                return ScriptedTransport.reply(200, Self.refreshAnswer, for: request)
            }
            return ScriptedTransport.reply(200, #"{"id":"ok","amount":{"amountMinor":0,"currency":"EUR"}}"#, for: request)
        }
        let expiring = AuthTokens(
            accessToken: "access-1", refreshToken: "refresh-1", accessTokenExpiresAt: Self.now.addingTimeInterval(10))

        _ = try await client(transport, store: InMemoryTokenStore(expiring)).send(Endpoint<Item>(.get, "/x"))

        #expect(transport.requests.map { $0.url!.path() } == ["/api/v1/auth/refresh", "/api/v1/x"])
        #expect(transport.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer access-2")
    }

    @Test func aRefreshThatFailsOnTheNetworkKeepsTheSession() async throws {
        let transport = ScriptedTransport { request in
            if request.url!.path().hasSuffix("/auth/refresh") {
                throw URLError(.timedOut)
            }
            return ScriptedTransport.reply(401, ScriptedTransport.errorBody("TOKEN_EXPIRED"), for: request)
        }
        let store = InMemoryTokenStore(Self.validTokens)
        let sessionEnded = CallCounter()

        await #expect(throws: APIError.transport(.timedOut)) {
            try await client(transport, store: store, sessionEnded: sessionEnded).send(Endpoint<Item>(.get, "/x"))
        }
        #expect(store.load() == Self.validTokens)
        #expect(sessionEnded.value == 0)
    }

    @Test func signedOutCallsFailWithoutTouchingTheNetwork() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(200, "{}", for: $0) }
        let sessionEnded = CallCounter()

        await #expect(throws: APIError.sessionEnded) {
            try await client(transport, store: InMemoryTokenStore(), sessionEnded: sessionEnded)
                .send(Endpoint<Item>(.get, "/x"))
        }
        #expect(transport.requests.isEmpty)
        #expect(sessionEnded.value == 1)
    }
}
