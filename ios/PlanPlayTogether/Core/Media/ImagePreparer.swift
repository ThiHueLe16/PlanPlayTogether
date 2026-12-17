import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Turns a picked photo into an upload: decoded with its orientation applied, scaled down to the kind's
/// `maxPixelSize` while decoding, flattened onto white if it has transparency (JPEG has none), and re-encoded as
/// JPEG **without any metadata** — so no GPS position, camera serial or capture time leaves the device. Lowers the
/// quality until the result fits `PreparedImage.maxBytes`.
struct ImagePreparer: Sendable {
    enum Failure: Error, Hashable, Sendable {
        /// Not an image ImageIO can read.
        case unreadable
        /// Still above the size limit at the lowest quality.
        case tooLarge
    }

    var qualities: [Double] = [0.82, 0.7, 0.55, 0.4]

    func prepare(_ data: Data, for kind: MediaKind) throws(Failure) -> PreparedImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw .unreadable }
        return try prepare(source, for: kind)
    }

    /// For large originals (the picker's temporary file): the file is read while decoding, not loaded whole.
    func prepare(contentsOf url: URL, for kind: MediaKind) throws(Failure) -> PreparedImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw .unreadable }
        return try prepare(source, for: kind)
    }

    private func prepare(_ source: CGImageSource, for kind: MediaKind) throws(Failure) -> PreparedImage {
        guard CGImageSourceGetCount(source) > 0 else { throw .unreadable }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // applies the EXIF orientation
            kCGImageSourceThumbnailMaxPixelSize: kind.maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let image = Self.opaque(decoded) else {
            throw .unreadable
        }
        for quality in qualities {
            if let jpeg = Self.encode(image, quality: quality), jpeg.count <= PreparedImage.maxBytes {
                return PreparedImage(data: jpeg, contentType: .jpeg, pixelWidth: image.width, pixelHeight: image.height)
            }
        }
        throw .tooLarge
    }

    /// Transparent pixels would turn black in a JPEG: draw the image onto white first.
    private static func opaque(_ image: CGImage) -> CGImage? {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return image
        default:
            guard let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
                return nil
            }
            let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(bounds)
            context.draw(image, in: bounds)
            return context.makeImage()
        }
    }

    /// A fresh JPEG from pixels only: no properties are copied from the source, so no EXIF/GPS/TIFF data.
    private static func encode(_ image: CGImage, quality: Double) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        let properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}
