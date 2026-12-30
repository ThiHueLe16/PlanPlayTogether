import Foundation

/// Reads the `Retry-After` header. The server sends whole seconds; the HTTP-date form is not used and is ignored.
enum RetryAfter {
    static func seconds(from header: String?) -> Int? {
        guard let header, let seconds = Int(header.trimmingCharacters(in: .whitespaces)), seconds >= 0 else {
            return nil
        }
        return seconds
    }
}
