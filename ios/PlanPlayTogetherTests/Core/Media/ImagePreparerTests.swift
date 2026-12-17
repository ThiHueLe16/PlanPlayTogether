import Foundation
import ImageIO
import Testing
@testable import PlanPlayTogether

struct ImagePreparerTests {
    @Test func scalesDownToTheKindsLimitAndReencodesAsJPEG() throws {
        let prepared = try ImagePreparer().prepare(TestImages.jpeg(width: 4000, height: 3000), for: .eventPhoto)
        #expect(prepared.contentType == .jpeg)
        #expect(prepared.pixelWidth == 2048)
        #expect(prepared.pixelHeight == 1536)
        #expect(prepared.data.count <= PreparedImage.maxBytes)

        let avatar = try ImagePreparer().prepare(TestImages.jpeg(width: 4000, height: 3000), for: .avatar)
        #expect(max(avatar.pixelWidth, avatar.pixelHeight) == 1024)
    }

    @Test func neverEnlargesSmallImages() throws {
        let prepared = try ImagePreparer().prepare(TestImages.jpeg(width: 300, height: 200), for: .chatImage)
        #expect(prepared.pixelWidth == 300)
        #expect(prepared.pixelHeight == 200)
    }

    @Test func stripsLocationAndCameraMetadata() throws {
        let original = TestImages.jpeg(width: 800, height: 600, gps: true)
        #expect(TestImages.properties(of: original)[kCGImagePropertyGPSDictionary] != nil)

        let prepared = try ImagePreparer().prepare(original, for: .eventPhoto)

        let properties = TestImages.properties(of: prepared.data)
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        #expect(exif?[kCGImagePropertyExifBodySerialNumber] == nil)
        #expect(exif?[kCGImagePropertyExifDateTimeOriginal] == nil)
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        #expect(tiff?[kCGImagePropertyTIFFMake] == nil)
        #expect(tiff?[kCGImagePropertyTIFFModel] == nil)
    }

    @Test func transparentPNGsBecomeJPEGsOnWhite() throws {
        let prepared = try ImagePreparer().prepare(TestImages.transparentPNG(width: 200, height: 200), for: .avatar)

        #expect(prepared.contentType == .jpeg)
        let corner = TestImages.pixel(of: prepared.data, x: 2, y: 2)
        #expect(corner.red > 240 && corner.green > 240 && corner.blue > 240)
        let center = TestImages.pixel(of: prepared.data, x: 100, y: 100)
        #expect(center.red > 200 && center.green < 60 && center.blue < 60)
    }

    @Test func readsLargeOriginalsFromAFile() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).jpg")
        try TestImages.jpeg(width: 3000, height: 2000, gps: true).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let prepared = try ImagePreparer().prepare(contentsOf: url, for: .planCover)

        #expect(prepared.pixelWidth == 2048)
        #expect(TestImages.properties(of: prepared.data)[kCGImagePropertyGPSDictionary] == nil)
    }

    @Test func appliesTheOrientationToThePixels() throws {
        // Orientation 6 = rotated 90°: a 400 × 300 sensor image is shown 300 × 400.
        let prepared = try ImagePreparer().prepare(TestImages.jpeg(width: 400, height: 300, orientation: 6), for: .eventPhoto)
        #expect(prepared.pixelWidth == 300)
        #expect(prepared.pixelHeight == 400)
        let orientation = TestImages.properties(of: prepared.data)[kCGImagePropertyOrientation] as? Int
        #expect(orientation == nil || orientation == 1)
    }

    @Test func rejectsWhatIsNotAnImageAndWhatStaysTooLarge() {
        #expect(throws: ImagePreparer.Failure.unreadable) {
            try ImagePreparer().prepare(Data("not an image".utf8), for: .receipt)
        }
        #expect(throws: ImagePreparer.Failure.tooLarge) {
            try ImagePreparer(qualities: []).prepare(TestImages.jpeg(width: 10, height: 10), for: .receipt)
        }
    }
}
