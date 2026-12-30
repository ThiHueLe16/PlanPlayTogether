/// What an upload is for (contract §5). An upload can only be attached where its kind fits.
enum MediaKind: String, Codable, Hashable, Sendable, CaseIterable {
    case avatar = "AVATAR"
    case planCover = "PLAN_COVER"
    case eventPhoto = "EVENT_PHOTO"
    case receipt = "RECEIPT"
    case proof = "PROOF"
    case chatImage = "CHAT_IMAGE"

    /// The longest side the app uploads for this kind, in pixels.
    var maxPixelSize: Int {
        switch self {
        case .avatar: 1024
        case .planCover, .eventPhoto, .chatImage: 2048
        // Receipts and payment proofs are read for their small print.
        case .receipt, .proof: 3072
        }
    }
}
