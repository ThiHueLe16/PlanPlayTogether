import UIKit

/// A small preview of a picked photo, decoded off the main thread (a large HEIC takes a moment).
enum PhotoThumbnail {
    /// Fits the photo's longer side to `points` at the screen's `scale`, keeping the aspect ratio; never scales a
    /// small photo up.
    static func make(from data: Data, points: CGFloat, scale: CGFloat) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
            let longer = max(image.size.width * image.scale, image.size.height * image.scale)
            let factor = min(1, points * scale / longer)
            let size = CGSize(width: image.size.width * factor, height: image.size.height * factor)
            return await image.byPreparingThumbnail(ofSize: size)
        }.value
    }
}
