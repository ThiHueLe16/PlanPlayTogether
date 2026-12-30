/// The line under the code field.
enum OtpMessage: Hashable, Sendable {
    case info(String)
    case problem(String)
}
