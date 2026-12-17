import Foundation

/// One API call: what to send and what it answers with. Feature repositories build these; `APIClient` sends them.
struct Endpoint<Response: Decodable & Sendable>: Sendable {
    let method: HTTPMethod
    /// Relative to the API base URL, e.g. `/plans/0193…/expenses`.
    let path: String
    let query: [URLQueryItem]
    let body: (any Encodable & Sendable)?
    /// `false` only for the public auth endpoints.
    let requiresAuth: Bool
    let idempotencyKey: IdempotencyKey?

    init(
        _ method: HTTPMethod,
        _ path: String,
        query: [URLQueryItem] = [],
        body: (any Encodable & Sendable)? = nil,
        requiresAuth: Bool = true,
        idempotencyKey: IdempotencyKey? = nil
    ) {
        self.method = method
        self.path = path
        self.query = query
        self.body = body
        self.requiresAuth = requiresAuth
        self.idempotencyKey = idempotencyKey
    }
}
