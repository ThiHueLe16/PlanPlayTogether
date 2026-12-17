import Foundation

/// Image bytes ready to upload: re-encoded, resized, without metadata.
struct PreparedImage: Hashable, Sendable {
    /// The server's limit (contract §5).
    static let maxBytes = 10_485_760

    let data: Data
    let contentType: ImageContentType
    let pixelWidth: Int
    let pixelHeight: Int
}
