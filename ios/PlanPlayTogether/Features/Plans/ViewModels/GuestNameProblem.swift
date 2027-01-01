/// What to tell the user in the guest name sheet when adding or renaming a guest was refused (both entry points:
/// the plan screen and plan settings).
enum GuestNameProblem {
    static func message(for error: APIError) -> String? {
        if error.code == .validationFailed {
            return String(localized: "Enter a name of up to 60 characters.")
        }
        return ErrorPresentation(error)?.message
    }
}
