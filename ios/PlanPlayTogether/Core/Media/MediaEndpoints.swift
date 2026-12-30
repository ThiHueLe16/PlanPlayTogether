/// The media API calls (contract §5).
enum MediaEndpoints {
    static func requestUpload(_ body: UploadRequestBody) -> Endpoint<UploadSlot> {
        Endpoint(.post, "/media/uploads", body: body)
    }

    static func complete(mediaId: String) -> Endpoint<UploadedMedia> {
        Endpoint(.post, "/media/\(mediaId)/complete")
    }
}
