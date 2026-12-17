/// Why a realtime send failed or a subscription stream ended.
enum RealtimeError: Error, Hashable, Sendable {
    /// Not connected right now: use the REST fallback (e.g. `POST /plans/{id}/messages`).
    case notConnected
    /// The body could not be encoded as JSON.
    case invalidPayload
    /// The server refused this subscription (`NOT_PLAN_MEMBER`, `PLAN_NOT_FOUND`, `FORBIDDEN`); it is not retried.
    case refused(APIServerError)
    /// The session is gone: sign in again.
    case sessionEnded
    /// The user signed out or in as someone else; subscriptions of the previous sign-in are closed.
    case sessionChanged
}
