/// Why no code was sent, as the login screen shows it.
struct LoginProblem: Hashable, Sendable {
    let message: String
    /// Offer "Use email instead" (text messages unavailable or refused).
    let suggestsEmail: Bool
}
