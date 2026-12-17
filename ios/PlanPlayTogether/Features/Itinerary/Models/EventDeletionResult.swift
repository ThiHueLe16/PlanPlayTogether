/// The answer of `DELETE /events/{eventId}`: what happened to the event's expenses and photos.
struct EventDeletionResult: Decodable, Hashable, Sendable {
    /// Moved to plan level (all of them, or those the caller may not delete).
    let movedExpenseCount: Int
    let deletedExpenseCount: Int
    let deletedPhotoCount: Int
}
