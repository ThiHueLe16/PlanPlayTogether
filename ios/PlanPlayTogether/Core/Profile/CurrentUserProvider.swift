/// Who the signed-in user is, for screens that compare people with "me" (who's going, who may delete what).
protocol CurrentUserProvider: Sendable {
    /// My user id; fetched once per sign-in.
    func userId() async throws(APIError) -> String
}
