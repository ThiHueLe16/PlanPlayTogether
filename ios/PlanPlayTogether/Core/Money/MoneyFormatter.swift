import Foundation

/// Formats `Money` for display with the currency's own number of decimals (JPY "¥3,000", KWD "KWD 1.234"),
/// computed with `Decimal` from the minor units — never through `Double`.
struct MoneyFormatter: Sendable {

    enum SignDisplay: Sendable {
        /// "−€12.50" for negative amounts only.
        case automatic
        /// "€12.50" for any sign (the caller says "you owe" / "owes you").
        case never
        /// "+€12.50" / "−€12.50"; zero has no sign.
        case always
    }

    let locale: Locale

    init(locale: Locale = .autoupdatingCurrent) {
        self.locale = locale
    }

    func string(from money: Money, sign: SignDisplay = .automatic) -> String {
        guard let exponent = CurrencyMinorUnits.exponent(of: money.currency),
              let amount = money.decimalAmount else {
            // Unknown currency: show the raw minor units rather than guessing an exponent.
            return "\(money.amountMinor) \(money.currency)"
        }
        let style = Decimal.FormatStyle.Currency(code: money.currency, locale: locale)
            .precision(.fractionLength(exponent))
            .sign(strategy: signStrategy(sign))
        return sign == .never ? (amount < 0 ? -amount : amount).formatted(style) : amount.formatted(style)
    }

    private func signStrategy(_ sign: SignDisplay) -> CurrencyFormatStyleConfiguration.SignDisplayStrategy {
        switch sign {
        case .automatic, .never: .automatic
        case .always: .always(showZero: false)
        }
    }
}
