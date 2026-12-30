import Foundation
import Observation

/// The second sign-in step: enter the 6-digit code, or ask for a new one.
///
/// Every verify uses one of the challenge's 5 attempts (contract §3), so a code is never sent twice for the same
/// input, and the screen says how many tries are left.
@MainActor
@Observable
final class OtpVerifyViewModel {
    static let codeLength = 6
    /// Wait before offering "Send a new code" (the server allows 3 sends per 15 minutes).
    static let resendCooldown: TimeInterval = 30
    /// Waits longer than the send window (15 min) mean the per-identifier lock, not just this challenge.
    static let longLockout = 15 * 60

    /// Digits only, at most 6 (pasted text and the keyboard's suggestion are cleaned up).
    var code = "" {
        didSet {
            let digits = String(code.unicodeScalars.filter { ("0"..."9").contains($0) }.prefix(Self.codeLength)
                .map(Character.init))
            if digits != code { code = digits }
        }
    }

    let identifier: SignInIdentifier
    private(set) var isVerifying = false
    private(set) var isResending = false
    /// What went wrong (or "We sent a new code"), shown under the field.
    private(set) var message: OtpMessage?
    /// The current code can no longer be used (expired, used up): only a new code helps.
    private(set) var needsNewCode = false
    private(set) var resendAvailableAt: Date

    @ObservationIgnored private var challenge: OtpChallenge
    /// The code last sent to the server, so the same wrong code isn't sent again (each try costs an attempt).
    @ObservationIgnored private var lastTriedCode: String?
    @ObservationIgnored private let repository: any AuthRepository
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let onSignedIn: @MainActor (SignInResult) async -> Void

    init(
        pending: PendingSignIn,
        repository: any AuthRepository,
        now: @escaping @Sendable () -> Date = Date.init,
        onSignedIn: @escaping @MainActor (SignInResult) async -> Void
    ) {
        identifier = pending.identifier
        challenge = pending.challenge
        resendAvailableAt = pending.sentAt.addingTimeInterval(Self.resendCooldown)
        self.repository = repository
        self.now = now
        self.onSignedIn = onSignedIn
    }

    var canVerify: Bool {
        // Not during a resend: the new code closes the current challenge.
        code.count == Self.codeLength && !isVerifying && !isResending && !needsNewCode && code != lastTriedCode
    }

    /// Seconds until "Send a new code" may be pressed (0 = now). The view asks once a second.
    func secondsUntilResend(at date: Date) -> Int {
        max(0, Int(resendAvailableAt.timeIntervalSince(date).rounded(.up)))
    }

    func canResend(at date: Date) -> Bool {
        !isResending && !isVerifying && secondsUntilResend(at: date) == 0
    }

    /// The view calls this whenever the code changes: a complete code is verified right away.
    func codeChanged() async {
        if canVerify { await verify() }
    }

    func verify() async {
        guard canVerify else { return }
        let attempt = code
        lastTriedCode = attempt
        isVerifying = true
        defer { isVerifying = false }
        do {
            let result = try await repository.verifyCode(attempt, challengeId: challenge.challengeId)
            await onSignedIn(result)
        } catch {
            handleVerifyFailure(error)
        }
    }

    func resend() async {
        guard canResend(at: now()) else { return }
        isResending = true
        defer { isResending = false }
        do {
            challenge = try await repository.requestCode(identifier)
            code = ""
            lastTriedCode = nil
            needsNewCode = false
            resendAvailableAt = now().addingTimeInterval(Self.resendCooldown)
            message = .info(String(localized: "We sent a new code to \(identifier.masked)."))
        } catch {
            if let wait = error.serverError.flatMap({ $0.code == .rateLimited ? $0.retryAfterSeconds : nil }) {
                resendAvailableAt = now().addingTimeInterval(TimeInterval(wait))
                message = .problem(String(localized: "Too many codes were requested. Try again in \(WaitTime.text(seconds: wait))."))
            } else if let presentation = ErrorPresentation(error) {
                message = .problem(presentation.message)
            }
        }
    }

    private func handleVerifyFailure(_ error: APIError) {
        guard let server = error.serverError else {
            // Offline, timeout: the code may still be right, so it can be sent again.
            lastTriedCode = nil
            if let presentation = ErrorPresentation(error) { message = .problem(presentation.message) }
            return
        }
        switch server.code {
        case .otpInvalid:
            code = ""
            if let left = server.details?["remainingAttempts"]?.int64Value {
                needsNewCode = left <= 0
                message = .problem(left <= 0
                    ? String(localized: "That code isn't right. Send yourself a new one.")
                    : String(localized: "That code isn't right. \(left) tries left."))
            } else {
                // No attempts count: the server no longer knows this challenge, so no code can work.
                needsNewCode = true
                resendAvailableAt = min(resendAvailableAt, now())
                message = .problem(String(localized: "This code can't be used any more. Send yourself a new one."))
            }
        case .otpExpired:
            needsNewCode = true
            resendAvailableAt = min(resendAvailableAt, now())
            message = .problem(String(localized: "This code has expired. Send yourself a new one."))
        case .otpTooManyAttempts:
            needsNewCode = true
            let wait = server.retryAfterSeconds ?? 0
            resendAvailableAt = now().addingTimeInterval(TimeInterval(wait))
            if wait > Self.longLockout && identifier.channel == .email {
                // The 24-hour lock for codes: the email's sign-in link still works.
                message = .problem(String(localized: "Too many wrong codes. Use the sign-in link in your email instead."))
            } else if wait > 0 {
                message = .problem(String(localized: "Too many wrong codes. You can ask for a new one in \(WaitTime.text(seconds: wait))."))
            } else {
                message = .problem(String(localized: "Too many wrong codes. Send yourself a new one."))
            }
        default:
            lastTriedCode = nil
            if let presentation = ErrorPresentation(error) { message = .problem(presentation.message) }
        }
    }
}
