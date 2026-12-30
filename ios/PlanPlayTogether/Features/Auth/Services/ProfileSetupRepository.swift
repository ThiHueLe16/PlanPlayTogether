/// The profile a new user sets up after the first sign-in.
protocol ProfileSetupRepository: Sendable {
    func loadProfile() async throws(APIError) -> UserProfile

    /// Advisory: saving can still answer `409 HANDLE_TAKEN`.
    func checkHandle(_ handle: String) async throws(APIError) -> HandleAvailability

    /// Sets handle and display name (this completes the profile).
    func saveNames(handle: String, displayName: String) async throws(APIError) -> UserProfile

    /// Attaches a completed `AVATAR` upload.
    func setAvatar(mediaId: String) async throws(APIError) -> UserProfile
}
