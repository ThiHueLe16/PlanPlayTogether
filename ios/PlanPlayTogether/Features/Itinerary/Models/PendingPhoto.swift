import Foundation

/// A picked photo on its way to an event: uploaded, then attached. A failed one can be tried again.
struct PendingPhoto: Hashable, Sendable, Identifiable {
    enum Status: Hashable, Sendable {
        case waiting
        case uploading
        case failed(String)
    }

    let id: UUID
    /// The picker's temporary copy; deleted once the photo is attached or discarded.
    let file: URL
    /// Uploaded but not attached yet: a retry attaches it instead of uploading again.
    var mediaId: String?
    /// An attach of `mediaId` was sent and its answer lost: it may have gone through (an upload is used once, so a
    /// retry then answers `MEDIA_NOT_FOUND`).
    var mayBeAttached = false
    var status: Status = .waiting

    init(id: UUID = UUID(), file: URL) {
        self.id = id
        self.file = file
    }

    var isFailed: Bool {
        guard case .failed = status else { return false }
        return true
    }
}
