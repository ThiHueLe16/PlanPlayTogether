import Foundation

/// Everything an `APIClient` call can fail with.
enum APIError: Error, Hashable, Sendable {
    /// The server answered with the error envelope.
    case server(APIServerError)
    /// No usable answer: offline, timeout, TLS, DNS …
    case transport(URLError.Code)
    /// A non-2xx answer without a readable envelope (a proxy page, an empty 502 …).
    case unexpectedStatus(Int, traceId: String?)
    /// A 2xx answer whose body did not match the expected type.
    case decoding(String)
    /// The request could not be built (bad path, unencodable body): a programming error.
    case invalidRequest(String)
    /// The session is gone (refresh token unknown, expired or reused): the user must sign in again.
    case sessionEnded
    /// The request was started by an earlier sign-in (the user signed out or in meanwhile); it was dropped rather
    /// than sent with the new session's token. Not shown to users.
    case sessionChanged
    /// The stored session can't be read right now (Keychain locked before first unlock): retry later; still signed in.
    case sessionUnavailable
    case cancelled

    var serverError: APIServerError? {
        guard case .server(let error) = self else { return nil }
        return error
    }

    var code: APIErrorCode? { serverError?.code }

    /// Whether sending the same request again later may succeed without changing it.
    var isRetryable: Bool {
        switch self {
        case .transport, .sessionUnavailable:
            return true
        case .unexpectedStatus(let status, _):
            return status >= 500 || status == 429
        case .server(let error):
            if error.code == .otpTooManyAttempts { return false } // a new code is needed, not a retry
            return error.status >= 500 || error.status == 429 || error.code == .requestInProgress
        case .decoding, .invalidRequest, .sessionEnded, .sessionChanged, .cancelled:
            return false
        }
    }

    /// The failure is about reaching the server, not about the request: a still-valid token may be used instead
    /// of a refresh that failed this way.
    var isTransient: Bool {
        switch self {
        case .transport: true
        case .unexpectedStatus(let status, _): status >= 500
        case .server(let error): error.status >= 500 || error.status == 429
        default: false
        }
    }
}
