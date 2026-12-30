import Foundation

/// An email address or phone number in the server's canonical form (contract §3, backend `IdentifierNormalizer`):
/// email trimmed and lower-cased; a phone number in E.164 after removing spaces, `-`, `.`, `(` and `)`.
/// Checking here only saves a round trip — the server checks the same rules.
struct SignInIdentifier: Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let channel: SignInChannel
    let value: String

    /// Same pattern as the backend: one plain mailbox, no quoting, comments or list separators.
    private static let email = try! NSRegularExpression(
        pattern: #"^(?!\.)(?!.*\.\.)[a-z0-9._%+-]{1,64}(?<!\.)@(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9-]{2,63}$"#)
    private static let e164 = try! NSRegularExpression(pattern: #"^\+[1-9][0-9]{6,14}$"#)
    private static let maxEmailLength = 254
    /// Java's `[\s().-]`: ASCII whitespace, parentheses, dot and dash.
    private static let phoneSeparators = Set(" \t\n\u{0B}\u{0C}\r().-".unicodeScalars)

    init?(_ raw: String, channel: SignInChannel) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let value: String
        switch channel {
        case .email:
            value = trimmed.lowercased()
            guard value.utf16.count <= Self.maxEmailLength, Self.matchesWhole(Self.email, value) else { return nil }
        case .sms:
            value = String(String.UnicodeScalarView(trimmed.unicodeScalars.filter { !Self.phoneSeparators.contains($0) }))
            guard Self.matchesWhole(Self.e164, value) else { return nil }
        }
        self.channel = channel
        self.value = value
    }

    /// For "we sent a code to …": the email's first letter and domain, or the number's last digits.
    var masked: String {
        switch channel {
        case .email:
            let parts = value.split(separator: "@", maxSplits: 1)
            guard parts.count == 2, let first = parts[0].first else { return value }
            return "\(first)•••@\(parts[1])"
        case .sms:
            return "•••• " + value.suffix(4)
        }
    }

    // Personal data: never in logs.
    var description: String { "SignInIdentifier(\(channel.rawValue), <redacted>)" }
    var debugDescription: String { description }

    /// `$` in ICU also matches before a final newline; requiring the match to cover the whole string avoids that.
    private static func matchesWhole(_ regex: NSRegularExpression, _ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return regex.firstMatch(in: text, range: range)?.range == range
    }
}
