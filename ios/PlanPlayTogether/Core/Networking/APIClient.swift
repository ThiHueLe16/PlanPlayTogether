import Foundation

/// Sends `Endpoint`s to the API with the session's access token.
///
/// On `401 TOKEN_EXPIRED` it refreshes once (through `AuthSession`) and retries the same request, with the same
/// `Idempotency-Key`. When the session is gone it calls `onSessionEnded` and throws `APIError.sessionEnded`.
/// A request never moves to another sign-in: if the user signs out or in while it runs, it fails with
/// `APIError.sessionChanged`.
final class APIClient: Sendable {
    private let transport: any HTTPTransport
    private let factory: RequestFactory
    private let reader = ResponseReader()
    private let session: AuthSession
    private let onSessionEnded: @Sendable () async -> Void

    init(
        baseURL: URL,
        transport: any HTTPTransport = URLSessionTransport(),
        session: AuthSession,
        onSessionEnded: @escaping @Sendable () async -> Void = {}
    ) {
        self.transport = transport
        self.factory = RequestFactory(baseURL: baseURL)
        self.session = session
        self.onSessionEnded = onSessionEnded
    }

    func send<Response>(_ endpoint: Endpoint<Response>) async throws(APIError) -> Response {
        guard endpoint.requiresAuth else {
            let (data, response) = try await perform(endpoint, accessToken: nil)
            return try reader.read(Response.self, data: data, response: response)
        }

        let grant = try await grantOrEnd { () async throws(APIError) in try await session.accessToken() }
        let (data, response) = try await perform(endpoint, accessToken: grant.token)
        guard response.statusCode == 401 else {
            return try reader.read(Response.self, data: data, response: response)
        }

        switch reader.error(data: data, response: response).code {
        case .tokenExpired?:
            // One retry, with a refreshed token of the same sign-in (never another session's).
            let fresh = try await grantOrEnd { () async throws(APIError) in
                try await session.accessToken(replacing: grant)
            }
            let (retryData, retryResponse) = try await perform(endpoint, accessToken: fresh.token)
            if retryResponse.statusCode == 401,
               reader.error(data: retryData, response: retryResponse).code == .unauthenticated {
                try await endSession(ifCurrent: fresh)
            }
            return try reader.read(Response.self, data: retryData, response: retryResponse)
        case .unauthenticated?:
            try await endSession(ifCurrent: grant)
            return try reader.read(Response.self, data: data, response: response)
        default:
            return try reader.read(Response.self, data: data, response: response)
        }
    }

    /// A grant from `body`; signed out (no tokens, or the refresh was refused) ends the session.
    private func grantOrEnd(
        _ body: () async throws(APIError) -> AccessGrant?
    ) async throws(APIError) -> AccessGrant {
        do {
            if let grant = try await body() {
                return grant
            }
        } catch .sessionEnded {
            // handled below
        }
        await onSessionEnded()
        throw .sessionEnded
    }

    /// `401 UNAUTHENTICATED`: ends the session if `grant` still belongs to it; otherwise the user signed in again
    /// meanwhile and this request of the old session is dropped (`.sessionChanged`).
    private func endSession(ifCurrent grant: AccessGrant) async throws(APIError) {
        if await session.endSession(ifCurrent: grant) {
            await onSessionEnded()
            throw .sessionEnded
        }
        throw .sessionChanged
    }

    private func perform<Response>(
        _ endpoint: Endpoint<Response>, accessToken: String?
    ) async throws(APIError) -> (Data, HTTPURLResponse) {
        try await transport.perform(factory.request(for: endpoint, accessToken: accessToken))
    }
}
