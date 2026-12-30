import Foundation

/// The rules for a text message as the server applies them (contract §9): trimmed, 1–4000 characters counted as
/// Unicode code points, newlines allowed. Invisible characters the server refuses are left to its answer.
enum ChatDraft {
    static let maxLength = 4000
    /// From here on the composer shows how many characters are left.
    static let counterFrom = 3800

    static func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func length(_ text: String) -> Int {
        normalized(text).unicodeScalars.count
    }

    static func canSend(_ text: String) -> Bool {
        let length = length(text)
        return length > 0 && length <= maxLength
    }

    /// Characters left, once the draft is long enough for it to matter.
    static func remaining(_ text: String) -> Int? {
        let length = length(text)
        return length >= counterFrom ? maxLength - length : nil
    }
}
