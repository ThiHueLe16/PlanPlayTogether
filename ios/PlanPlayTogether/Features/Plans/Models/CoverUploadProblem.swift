/// What the plan forms say when a cover photo couldn't be uploaded.
enum CoverUploadProblem {
    static func message(for error: MediaUploadError) -> String {
        switch error {
        case .unreadableImage: String(localized: "This photo can't be read. Pick another one.")
        case .tooLarge: String(localized: "This photo is too large. Pick another one.")
        case .api(let apiError): ErrorPresentation(apiError)?.message ?? String(localized: "The cover wasn't uploaded.")
        default: String(localized: "The cover wasn't uploaded. Try again, or remove it.")
        }
    }
}
