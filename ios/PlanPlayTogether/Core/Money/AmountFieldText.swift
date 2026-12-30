import Foundation

/// The text of an amount field: an amount as the user would type it, and what to say when the typed text can't be
/// read. Shared by every form that takes an amount (expenses, payments).
enum AmountFieldText {
    /// "12.5" for €12.50: what `MoneyParser` reads back in any locale.
    static func plain(_ money: Money) -> String {
        guard var amount = money.decimalAmount else { return "" }
        return NSDecimalString(&amount, Locale(identifier: "en_US_POSIX"))
    }

    /// Why `MoneyParser` refused the text typed for an amount in `currency`.
    static func problem(for failure: MoneyParser.Failure, currency: String) -> String {
        switch failure {
        case .empty: String(localized: "Enter the amount.")
        case .unsupportedCurrency: String(localized: "This currency isn't supported.")
        case .notANumber: String(localized: "Enter an amount like 12.50.")
        case .ambiguousSeparator: String(localized: "Type it without a thousands separator, e.g. 1250.")
        case .tooManyDecimals(let allowed) where allowed == 0: String(localized: "\(currency) has no decimals.")
        case .tooManyDecimals(let allowed): String(localized: "At most \(allowed) decimals in \(currency).")
        case .tooLarge: String(localized: "This amount is too large.")
        }
    }
}
