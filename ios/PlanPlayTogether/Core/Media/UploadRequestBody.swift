/// Body of `POST /media/uploads`.
struct UploadRequestBody: Encodable, Sendable {
    let kind: MediaKind
    let contentType: ImageContentType
    let sizeBytes: Int
}
