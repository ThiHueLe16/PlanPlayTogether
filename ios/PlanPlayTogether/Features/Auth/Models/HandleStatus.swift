/// What the profile form knows about the typed handle.
enum HandleStatus: Hashable, Sendable {
    /// Nothing typed yet.
    case empty
    /// Breaks the format rules.
    case invalid
    case checking
    case available
    case taken
    /// The check failed (offline …); saving still tells.
    case unknown
}
