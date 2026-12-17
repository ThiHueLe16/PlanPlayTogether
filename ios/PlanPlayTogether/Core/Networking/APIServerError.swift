/// A non-2xx answer that carried the error envelope `{code, message, details, traceId}`.
struct APIServerError: Hashable, Sendable {
    let status: Int
    let code: APIErrorCode
    /// Human-readable English; may be shown to users, never branched on.
    let message: String
    let details: JSONValue?
    let traceId: String?
    /// From the `Retry-After` header (seconds), set on 429 and 503.
    let retryAfterSeconds: Int?

    var fieldErrors: [APIFieldError] {
        (details?["fieldErrors"]?.arrayValue ?? []).compactMap { entry in
            guard let field = entry["field"]?.stringValue else { return nil }
            return APIFieldError(field: field, message: entry["message"]?.stringValue ?? "")
        }
    }
}
