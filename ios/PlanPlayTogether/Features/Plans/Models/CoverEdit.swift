import Foundation

/// What the edit form does with the plan's cover.
enum CoverEdit: Hashable, Sendable {
    case keep
    /// A newly picked photo (its bytes, uploaded on save).
    case replace(Data)
    case remove
}
