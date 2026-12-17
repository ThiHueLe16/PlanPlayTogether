import Foundation

/// `201` of `POST /media/uploads`: where to PUT the bytes. The signed URL is a credential: never logged.
struct UploadSlot: Decodable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let mediaId: String
    let uploadUrl: URL
    let method: String
    /// Must be sent exactly (the URL is signed for them).
    let headers: [String: String]
    let expiresAt: Date

    var description: String { "UploadSlot(mediaId: \(mediaId), expiresAt: \(expiresAt), <url redacted>)" }
    var debugDescription: String { description }
}
