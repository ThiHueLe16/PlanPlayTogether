import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A photo from the picker as a temporary file of our own, so large originals are never loaded whole into memory.
/// Whoever receives it deletes the file when done (`discard()`).
struct PickedImageFile: Transferable, Sendable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent("picked-\(UUID().uuidString)")
                .appendingPathExtension(received.file.pathExtension)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedImageFile(url: copy)
        }
    }

    /// Deletes the temporary copy.
    func discard() {
        try? FileManager.default.removeItem(at: url)
    }
}
