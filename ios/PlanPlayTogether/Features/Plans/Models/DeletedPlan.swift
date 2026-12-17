import Foundation

/// An entry of `GET /plans/deleted`: a plan I deleted that can still be restored.
struct DeletedPlan: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    let title: String
    let deletedAt: Date
    let purgeAfter: Date
}
