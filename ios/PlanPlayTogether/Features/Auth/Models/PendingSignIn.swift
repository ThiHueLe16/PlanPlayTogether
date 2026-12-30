import Foundation

/// A code was sent: what the code screen needs (also the navigation value from the login screen).
struct PendingSignIn: Hashable, Sendable {
    let identifier: SignInIdentifier
    let challenge: OtpChallenge
    let sentAt: Date
}
