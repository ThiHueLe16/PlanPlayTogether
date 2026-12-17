import Foundation

/// An invite as the user brings it: a link `https://ppt.app/i/<token>` (Debug also `ppt://i/<token>`), or the
/// 8-character join code. The token is a secret: never logged.
struct InviteReference: Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    /// The `{tokenOrCode}` path segment.
    let value: String
    let isJoinCode: Bool

    private static let codeAlphabet = Set("ABCDEFGHJKLMNPQRSTUVWXYZ23456789".unicodeScalars)
    private static let tokenAlphabet = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_".unicodeScalars)
    private static let codeLength = 8
    private static let tokenLengths = 16...200

    /// From an opened link; `nil` for any other URL.
    init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let scheme = components.scheme?.lowercased()
        let host = components.host?.lowercased()
        let segments = components.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        let token: String?
        if scheme == "https", host == "ppt.app", segments.count == 2, segments[0] == "i" {
            token = segments[1]
        } else if scheme == "ppt", host == "i", segments.count == 1 {
            token = segments[0]
        } else {
            token = nil
        }
        guard let token, Self.isToken(token) else { return nil }
        self.init(value: token, isJoinCode: false)
    }

    /// From what the user typed or pasted: a link or a join code (case and spaces or dashes don't matter).
    init?(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), url.scheme != nil {
            self.init(url: url)
            return
        }
        let code = String(String.UnicodeScalarView(
            trimmed.uppercased().unicodeScalars.filter { $0 != " " && $0 != "-" }))
        guard code.unicodeScalars.count == Self.codeLength, code.unicodeScalars.allSatisfy(Self.codeAlphabet.contains)
        else { return nil }
        self.init(value: code, isJoinCode: true)
    }

    private init(value: String, isJoinCode: Bool) {
        self.value = value
        self.isJoinCode = isJoinCode
    }

    var description: String { isJoinCode ? "InviteReference(code)" : "InviteReference(<token redacted>)" }
    var debugDescription: String { description }

    private static func isToken(_ text: String) -> Bool {
        tokenLengths.contains(text.unicodeScalars.count) && text.unicodeScalars.allSatisfy(tokenAlphabet.contains)
    }
}
