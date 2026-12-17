import Foundation

/// For SwiftUI previews: "uploads" instantly without touching the network.
struct PreviewMediaUploader: MediaUploader {
    func upload(_ imageData: Data, as kind: MediaKind) async throws(MediaUploadError) -> UploadedMedia {
        UploadedMedia(mediaId: "preview-media", url: URL(string: "https://example.com/preview.jpg")!, thumbUrl: nil)
    }

    func upload(fileAt url: URL, as kind: MediaKind) async throws(MediaUploadError) -> UploadedMedia {
        try await upload(Data(), as: kind)
    }
}
