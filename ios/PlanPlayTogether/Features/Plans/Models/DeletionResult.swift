import Foundation

/// The answer of `DELETE /plans/{planId}`: the plan can be restored until `purgeAfter`.
struct DeletionResult: Decodable, Hashable, Sendable {
    let deletedAt: Date
    let purgeAfter: Date
}
