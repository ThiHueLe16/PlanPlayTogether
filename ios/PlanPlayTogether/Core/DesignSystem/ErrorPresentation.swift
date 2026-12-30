import Foundation

/// What an error screen or alert says about a failure. Never contains tokens, URLs or other secrets.
struct ErrorPresentation: Hashable, Sendable {
    let title: String
    let message: String
    /// Whether offering "Try again" makes sense.
    let canRetry: Bool

    init(title: String, message: String, canRetry: Bool) {
        self.title = title
        self.message = message
        self.canRetry = canRetry
    }

    /// `nil` for cancellation and for requests of a previous sign-in, which are not failures to show.
    init?(_ error: any Error) {
        if error is CancellationError { return nil }
        guard let error = error as? APIError else {
            self.init(
                title: String(localized: "Something went wrong"),
                message: String(localized: "Please try again."), canRetry: true)
            return
        }
        switch error {
        case .transport(.notConnectedToInternet), .transport(.networkConnectionLost), .transport(.dataNotAllowed):
            self.init(
                title: String(localized: "You're offline"),
                message: String(localized: "Check your connection and try again."), canRetry: true)
        case .transport(.timedOut), .transport, .unexpectedStatus(_, _):
            self.init(
                title: String(localized: "Can't reach the server"),
                message: String(localized: "Please try again in a moment."), canRetry: true)
        case .server(let server):
            // The contract allows showing `message` to users; the trace id helps support with server faults.
            let reference = server.status >= 500 ? server.traceId.map { "\n" + String(localized: "Reference: \($0)") } : nil
            self.init(title: String(localized: "Something went wrong"), message: server.message + (reference ?? ""),
                      canRetry: error.isRetryable)
        case .decoding, .invalidRequest:
            self.init(
                title: String(localized: "Something went wrong"),
                message: String(localized: "The app couldn't read the server's answer. Updating the app may help."),
                canRetry: true)
        case .sessionEnded:
            self.init(
                title: String(localized: "Signed out"),
                message: String(localized: "Please sign in again."), canRetry: false)
        case .sessionUnavailable:
            self.init(
                title: String(localized: "Unlock your device"),
                message: String(localized: "Your sign-in can't be read while the device is locked."), canRetry: true)
        case .cancelled, .sessionChanged:
            return nil
        }
    }
}
