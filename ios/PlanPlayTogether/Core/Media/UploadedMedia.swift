import Foundation

/// A completed (READY) upload (`POST /media/{id}/complete`). Attach it by `mediaId`, once. `url` is a short-lived
/// pre-signed GET URL: show it, never store or log it (cache images by `mediaId`).
struct UploadedMedia: Decodable, Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let mediaId: String
    let url: URL
    let thumbUrl: URL?

    var description: String { "UploadedMedia(mediaId: \(mediaId), <urls redacted>)" }
    var debugDescription: String { description }
}
