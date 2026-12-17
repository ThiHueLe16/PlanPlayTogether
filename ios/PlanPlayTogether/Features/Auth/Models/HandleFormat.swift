import Foundation

/// Handle rules (contract §4, backend `HandleNormalizer`): trimmed, ASCII only, lower-cased, 3–30 of `[a-z0-9_.]`.
enum HandleFormat {
    static let minLength = 3
    static let maxLength = 30
    private static let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789_.".unicodeScalars)

    /// The handle as the server stores it, or `nil` if it breaks the rules.
    static func normalized(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // ASCII before lower-casing, like the server: the Kelvin sign would otherwise fold to "k".
        guard trimmed.unicodeScalars.allSatisfy(\.isASCII) else { return nil }
        let handle = trimmed.lowercased()
        guard (minLength...maxLength).contains(handle.unicodeScalars.count),
              handle.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        return handle
    }
}
