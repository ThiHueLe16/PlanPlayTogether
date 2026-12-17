struct LiveProfileSetupRepository: ProfileSetupRepository {
    let api: APIClient

    func loadProfile() async throws(APIError) -> UserProfile {
        try await api.send(ProfileEndpoints.me)
    }

    func checkHandle(_ handle: String) async throws(APIError) -> HandleAvailability {
        try await api.send(ProfileEndpoints.handleAvailability(handle))
    }

    func saveNames(handle: String, displayName: String) async throws(APIError) -> UserProfile {
        try await api.send(ProfileEndpoints.update(ProfileUpdateBody(handle: handle, displayName: displayName)))
    }

    func setAvatar(mediaId: String) async throws(APIError) -> UserProfile {
        try await api.send(ProfileEndpoints.update(ProfileUpdateBody(avatarMediaId: mediaId)))
    }
}
