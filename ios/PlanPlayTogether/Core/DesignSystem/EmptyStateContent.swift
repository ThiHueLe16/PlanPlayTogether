/// What `AsyncStateView` shows when a load succeeded with nothing in it.
struct EmptyStateContent: Hashable, Sendable {
    let title: String
    let systemImage: String
    let message: String

    init(_ title: String, systemImage: String, message: String = "") {
        self.title = title
        self.systemImage = systemImage
        self.message = message
    }
}
