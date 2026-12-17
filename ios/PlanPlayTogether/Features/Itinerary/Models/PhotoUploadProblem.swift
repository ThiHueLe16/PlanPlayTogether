/// What the event screen says when a photo couldn't be uploaded.
enum PhotoUploadProblem {
    static func message(for error: MediaUploadError) -> String {
        switch error {
        case .unreadableImage: String(localized: "This photo can't be read.")
        case .tooLarge: String(localized: "This photo is too large.")
        case .api(let apiError): ErrorPresentation(apiError)?.message ?? String(localized: "The photo wasn't uploaded.")
        default: String(localized: "The photo wasn't uploaded. Try again.")
        }
    }
}
