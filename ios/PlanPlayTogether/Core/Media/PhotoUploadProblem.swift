/// What a screen says when a picked photo couldn't be uploaded (event photos, chat images).
enum PhotoUploadProblem {
    static func message(for error: MediaUploadError) -> String {
        switch error {
        case .unreadableImage: String(localized: "This photo can't be read.")
        case .tooLarge: String(localized: "This photo is too large.")
        case .api(let apiError): ErrorPresentation(apiError)?.message ?? String(localized: "The photo wasn't uploaded.")
        default: String(localized: "The photo wasn't uploaded. Try again.")
        }
    }

    /// Whether the same photo may upload on a later try.
    static func canRetry(_ error: MediaUploadError) -> Bool {
        switch error {
        case .unreadableImage, .tooLarge, .invalidSlot, .cancelled: false
        case .api(let apiError): apiError.isRetryable
        case .storageRejected, .slotExpired, .transport: true
        }
    }
}
