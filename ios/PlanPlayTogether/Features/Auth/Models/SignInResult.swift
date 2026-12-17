/// A successful verify: the session's tokens and who signed in.
struct SignInResult: Hashable, Sendable {
    let tokens: AuthTokens
    let profile: UserProfile
    let isNewUser: Bool
}
