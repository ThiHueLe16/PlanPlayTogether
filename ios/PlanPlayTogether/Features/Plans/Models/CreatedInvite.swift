import Foundation

/// The `201` answer of creating an invite: the only time its link (with the secret token) is known.
struct CreatedInvite: Decodable, Hashable, Sendable, Identifiable, CustomStringConvertible, CustomDebugStringConvertible {
    let inviteId: String
    let url: URL
    let joinCode: String
    let expiresAt: Date
    let maxUses: Int?

    var id: String { inviteId }

    var description: String { "CreatedInvite(inviteId: \(inviteId), <link and code redacted>)" }
    var debugDescription: String { description }
}
