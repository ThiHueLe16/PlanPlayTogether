/// For previews: a fixed signed-in user.
struct PreviewCurrentUserProvider: CurrentUserProvider {
    var id = "u-anna"

    func userId() async throws(APIError) -> String { id }
}
