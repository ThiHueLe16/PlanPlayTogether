import Foundation

/// Display name rules the app can check (contract §4): trimmed, 1–60 Unicode code points. Invisible and control
/// characters are refused by the server, whose field error is then shown.
enum DisplayNameFormat {
    static let maxLength = 60

    static func normalized(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...maxLength).contains(name.unicodeScalars.count) else { return nil }
        return name
    }
}
