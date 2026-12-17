/// The image types the server accepts for uploads.
enum ImageContentType: String, Codable, Hashable, Sendable {
    case jpeg = "image/jpeg"
    case png = "image/png"
    case heic = "image/heic"
}
