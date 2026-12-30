import Foundation

/// An exchange rate: 1 unit of `from` = `value` × `to`. Exact `Decimal`, positive, at most 10 integer digits and
/// 8 decimals (the server's `NUMERIC(18,8)`); sent and received as a decimal **string** such as "0.00620000"
/// (contract §1), never as a JSON number.
struct ExchangeRate: Codable, Sendable, Hashable {

    static let maxIntegerDigits = 10
    static let maxDecimals = 8

    enum Failure: Error, Equatable, Sendable {
        case notADecimal
        case notPositive
        case tooLarge
        case tooManyDecimals
    }

    let value: Decimal

    init(_ value: Decimal) throws(Failure) {
        guard value > 0 else { throw .notPositive }
        guard value < Self.integerLimit else { throw .tooLarge }
        guard Self.decimalPlaces(of: value) <= Self.maxDecimals else { throw .tooManyDecimals }
        self.value = value
    }

    /// The wire format, strictly: "0.0062" — digits, an optional `.` and decimals; nothing else.
    init(string: String) throws(Failure) {
        guard let match = string.wholeMatch(of: /([0-9]+)(?:\.([0-9]+))?/) else { throw .notADecimal }
        // Checked on the text, before `Decimal` could round away digits beyond its 38-digit precision.
        guard match.output.1.count <= Self.maxIntegerDigits else { throw .tooLarge }
        guard (match.output.2?.count ?? 0) <= Self.maxDecimals else { throw .tooManyDecimals }
        guard let value = Decimal(string: string, locale: Locale(identifier: "en_US_POSIX")) else {
            throw .notADecimal
        }
        try self.init(value)
    }

    /// What a user typed: surrounding whitespace ignored, `,` accepted as the decimal separator, ".5" means 0.5.
    init(userInput: String) throws(Failure) {
        var text = userInput.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        if text.hasPrefix(".") {
            text = "0" + text
        }
        try self.init(string: text)
    }

    init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        do {
            try self.init(string: raw)
        } catch {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Invalid exchange rate \"\(raw)\": \(error)"))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(string)
    }

    /// The plain decimal string, e.g. "0.0062" (no exponent notation, no grouping).
    var string: String {
        var copy = value
        return NSDecimalString(&copy, Locale(identifier: "en_US_POSIX"))
    }

    private static let integerLimit = Decimal(sign: .plus, exponent: maxIntegerDigits, significand: 1)

    private static func decimalPlaces(of value: Decimal) -> Int {
        var copy = value
        var rounded = Decimal()
        for places in 0...Self.maxDecimals {
            NSDecimalRound(&rounded, &copy, places, .plain)
            if rounded == value { return places }
        }
        return Self.maxDecimals + 1
    }
}
