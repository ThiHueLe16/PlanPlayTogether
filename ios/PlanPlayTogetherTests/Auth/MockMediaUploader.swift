import Foundation
import os
@testable import PlanPlayTogether

/// Hands out m1, m2, … unless told to fail; counts uploads.
final class MockMediaUploader: MediaUploader {
    typealias Handler = @Sendable (_ number: Int) async throws(MediaUploadError) -> UploadedMedia

    private let handler: Handler
    private let uploads = OSAllocatedUnfairLock(initialState: [MediaKind]())

    init(_ handler: @escaping Handler = { number throws(MediaUploadError) in MockMediaUploader.media("m\(number)") }) {
        self.handler = handler
    }

    static func media(_ id: String) -> UploadedMedia {
        UploadedMedia(mediaId: id, url: URL(string: "https://example.com/\(id)")!, thumbUrl: nil)
    }

    var kinds: [MediaKind] { uploads.withLock { $0 } }

    func upload(_ imageData: Data, as kind: MediaKind) async throws(MediaUploadError) -> UploadedMedia {
        let number = uploads.withLock { list in list.append(kind); return list.count }
        return try await handler(number)
    }

    func upload(fileAt url: URL, as kind: MediaKind) async throws(MediaUploadError) -> UploadedMedia {
        try await upload(Data(), as: kind)
    }
}
