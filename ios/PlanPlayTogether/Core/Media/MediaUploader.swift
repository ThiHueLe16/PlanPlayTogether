import Foundation

/// Uploads an image for later attaching (avatar, plan cover, event photo, receipt, proof, chat image).
protocol MediaUploader: Sendable {
    /// Prepares `imageData` (resize, strip metadata), uploads it and completes it.
    func upload(_ imageData: Data, as kind: MediaKind) async throws(MediaUploadError) -> UploadedMedia

    /// The same for a file (the photo picker's temporary copy): large originals are not loaded whole.
    func upload(fileAt url: URL, as kind: MediaKind) async throws(MediaUploadError) -> UploadedMedia
}
