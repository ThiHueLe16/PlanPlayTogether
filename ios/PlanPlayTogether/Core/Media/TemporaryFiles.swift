import Foundation
import os

/// Temporary files a screen took ownership of (picked photos waiting to be sent). Whatever is still here when the
/// owner goes away is deleted, however it went away: closed, or torn down by a sign-out.
final class TemporaryFiles: Sendable {
    private let files = OSAllocatedUnfairLock<Set<URL>>(initialState: [])

    func adopt(_ urls: [URL]) {
        files.withLock { $0.formUnion(urls) }
    }

    deinit {
        for file in files.withLock({ $0 }) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}
