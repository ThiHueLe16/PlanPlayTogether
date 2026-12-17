/// One entry of `details.fieldErrors` on a `400 VALIDATION_FAILED`.
struct APIFieldError: Hashable, Sendable {
    let field: String
    let message: String
}
