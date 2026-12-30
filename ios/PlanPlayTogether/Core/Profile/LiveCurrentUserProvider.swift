/// Reads `GET /users/me` once and keeps the id until the user signs out.
actor LiveCurrentUserProvider: CurrentUserProvider {
    private let api: APIClient
    private var cached: String?
    /// Bumped by `reset()`: an answer that was on its way for the previous user is dropped.
    private var generation = 0

    init(api: APIClient) {
        self.api = api
    }

    func userId() async throws(APIError) -> String {
        if let cached { return cached }
        let started = generation
        let profile = try await api.send(Endpoint<UserProfile>(.get, "/users/me"))
        guard started == generation else { throw .sessionChanged }
        cached = profile.id
        return profile.id
    }

    /// The user signed out (or the session ended).
    func reset() {
        generation += 1
        cached = nil
    }
}
