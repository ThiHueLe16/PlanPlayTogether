import Foundation

/// Why an upload failed.
enum MediaUploadError: Error, Hashable, Sendable {
    /// The picked file is not an image the app can read.
    case unreadableImage
    /// Above 10 MB even after re-encoding.
    case tooLarge
    /// The API refused or failed (`429 RATE_LIMITED` with `retryAfterSeconds`, `sessionEnded`, offline …).
    case api(APIError)
    /// The storage refused the PUT.
    case storageRejected(status: Int)
    /// The upload took longer than its signed URL is valid, twice.
    case slotExpired
    /// The server's upload slot doesn't fit the prepared bytes (a client/server mismatch).
    case invalidSlot
    /// The bytes never reached the storage (offline, timeout).
    case transport(URLError.Code)
    case cancelled
}
