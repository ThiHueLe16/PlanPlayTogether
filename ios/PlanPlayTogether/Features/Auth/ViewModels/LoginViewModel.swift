import Foundation
import Observation

/// The first sign-in step: the user enters an email address or phone number and asks for a code.
@MainActor
@Observable
final class LoginViewModel {
    var channel: SignInChannel = .email {
        didSet {
            guard channel != oldValue else { return }
            identifier = ""
            problem = nil
        }
    }

    var identifier = "" {
        didSet { if identifier != oldValue { problem = nil } }
    }

    /// Set once a code was sent; the view navigates to the code screen with it.
    var pendingSignIn: PendingSignIn?

    private(set) var isSending = false
    private(set) var problem: LoginProblem?

    @ObservationIgnored private let repository: any AuthRepository
    @ObservationIgnored private let now: @Sendable () -> Date

    init(repository: any AuthRepository, now: @escaping @Sendable () -> Date = Date.init) {
        self.repository = repository
        self.now = now
    }

    /// Whether "Send code" can be pressed (the identifier looks valid; the server checks again).
    var canSend: Bool {
        !isSending && SignInIdentifier(identifier, channel: channel) != nil
    }

    func sendCode() async {
        guard !isSending else { return }
        guard let identifier = SignInIdentifier(identifier, channel: channel) else {
            problem = LoginProblem(message: Self.invalidMessage(for: channel), suggestsEmail: false)
            return
        }
        isSending = true
        defer { isSending = false }
        do {
            let challenge = try await repository.requestCode(identifier)
            problem = nil
            pendingSignIn = PendingSignIn(identifier: identifier, challenge: challenge, sentAt: now())
        } catch {
            problem = Self.problem(for: error, channel: identifier.channel)
        }
    }

    /// From the "Use email instead" button shown when text messages can't be sent.
    func useEmailInstead() {
        channel = .email
    }

    private static func invalidMessage(for channel: SignInChannel) -> String {
        switch channel {
        case .email: String(localized: "Enter a valid email address.")
        case .sms: String(localized: "Enter your number with its country code, e.g. +49 151 1234 5678.")
        }
    }

    private static func problem(for error: APIError, channel: SignInChannel) -> LoginProblem? {
        if let server = error.serverError {
            let field = server.fieldErrors.first?.field
            switch server.code {
            case .validationFailed where field == "channel":
                return LoginProblem(
                    message: String(localized: "Sign-in by text message isn't available. Use your email instead."),
                    suggestsEmail: true)
            case .validationFailed where field == "identifier" && channel == .sms:
                return LoginProblem(
                    message: String(localized: "We can't send a code to this number. Check it, or use your email."),
                    suggestsEmail: true)
            case .validationFailed where field == "identifier":
                return LoginProblem(message: invalidMessage(for: channel), suggestsEmail: false)
            case .smsUnavailable:
                return LoginProblem(
                    message: String(localized: "Text messages can't be sent right now. Try again shortly, or use your email."),
                    suggestsEmail: true)
            case .rateLimited:
                let wait = server.retryAfterSeconds.map(WaitTime.text(seconds:)) ?? String(localized: "a few minutes")
                return LoginProblem(
                    message: String(localized: "Too many codes were requested. Try again in \(wait)."),
                    suggestsEmail: false)
            default:
                break
            }
        }
        return ErrorPresentation(error).map { LoginProblem(message: $0.message, suggestsEmail: false) }
    }
}
