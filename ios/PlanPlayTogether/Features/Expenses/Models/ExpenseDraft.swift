import Foundation

/// What the expense form holds, as typed, and the rules it is checked against before sending (contract §8):
/// title 1–120 characters on one line, an amount in the chosen currency (its decimals), a rate when that isn't the
/// plan currency, a payer, at least one participant, and per split type amounts that add up or weights ≥ 1.
struct ExpenseDraft: Hashable, Sendable {
    static let maxTitleLength = 120
    static let maxAmountMinor: Int64 = 1_000_000_000_000
    static let maxShares = 10_000

    var title = ""
    /// The amount paid, as typed in `currency`.
    var amountText = ""
    var currency: String
    /// 1 `currency` = rate × plan currency, as typed.
    var rateText = ""
    /// The suggested or saved rate the form started from: sent as is (with its source and `asOf`) while the
    /// typed rate still equals it, else the rate counts as typed by the user (`MANUAL`).
    var baseFx: FxSnapshot?
    var paidBy: String?
    var splitType: SplitType = .equal
    var participants: Set<String> = []
    /// EXACT: each participant's amount in the plan currency, as typed.
    var exactTexts: [String: String] = [:]
    /// SHARES: each participant's weight (1 when not set).
    var shares: [String: Int] = [:]
    var eventId: String?
    /// The receipt to keep or the one just uploaded; `nil` = none.
    var receiptMediaId: String?

    /// A new expense: paid by me, shared by everyone, in the plan currency.
    init(planCurrency: String, me: String?, members: [String] = [], eventId: String? = nil) {
        currency = planCurrency
        paidBy = me
        participants = Set(members)
        self.eventId = eventId
    }

    /// The form for editing `expense`.
    init(expense: ExpenseDetail) {
        let summary = expense.summary
        title = summary.title
        amountText = Self.plainText(summary.original)
        currency = summary.original.currency
        if summary.fx.source != .none {
            rateText = summary.fx.rate.string
            baseFx = summary.fx
        }
        paidBy = summary.paidBy.id
        splitType = expense.splitType
        participants = Set(expense.splits.map(\.user.id))
        for split in expense.splits {
            exactTexts[split.user.id] = Self.plainText(split.share)
            if let weight = split.sharesWeight { shares[split.user.id] = weight }
        }
        eventId = summary.eventId
        receiptMediaId = expense.receiptMediaId
    }

    /// "12.5" for €12.50: what the parser reads back in any locale.
    static func plainText(_ money: Money) -> String {
        guard var amount = money.decimalAmount else { return "" }
        return NSDecimalString(&amount, Locale(identifier: "en_US_POSIX"))
    }

    // MARK: Reading the draft

    func needsRate(planCurrency: String) -> Bool { currency != planCurrency }

    func original(locale: Locale) -> Money? {
        guard let money = try? MoneyParser.money(from: amountText, currency: currency, locale: locale),
              money.amountMinor > 0, money.amountMinor <= Self.maxAmountMinor else { return nil }
        return money
    }

    var rate: ExchangeRate? { try? ExchangeRate(userInput: rateText) }

    /// The snapshot to send: none in the plan currency; the base one while its rate is unchanged; else manual.
    func fx(planCurrency: String) -> FxSnapshot? {
        guard needsRate(planCurrency: planCurrency), let rate else { return nil }
        if let baseFx, baseFx.rate == rate, baseFx.source != .none { return baseFx }
        return FxSnapshot(rate: rate, source: .manual)
    }

    /// The total in the plan currency, as the server will store it.
    func convertedTotal(planCurrency: String, locale: Locale) -> Money? {
        guard let original = original(locale: locale) else { return nil }
        guard needsRate(planCurrency: planCurrency) else { return original }
        guard let rate else { return nil }
        return FxConversion.convert(original, rate: rate, to: planCurrency)
    }

    func shareWeight(of userId: String) -> Int { shares[userId] ?? 1 }

    func exactAmount(of userId: String, planCurrency: String, locale: Locale) -> Int64? {
        let text = exactTexts[userId] ?? ""
        return try? MoneyParser.minorUnits(from: text, currency: planCurrency, locale: locale)
    }

    /// The participants as sent, ordered by user id; `nil` while an EXACT amount can't be read.
    func participantBodies(planCurrency: String, locale: Locale) -> [ExpenseParticipantBody]? {
        var bodies: [ExpenseParticipantBody] = []
        for userId in participants.sorted(by: { $0.lowercased() < $1.lowercased() }) {
            switch splitType {
            case .equal:
                bodies.append(ExpenseParticipantBody(userId: userId))
            case .exact:
                guard let amount = exactAmount(of: userId, planCurrency: planCurrency, locale: locale) else { return nil }
                bodies.append(ExpenseParticipantBody(userId: userId, amountMinor: amount))
            case .shares:
                bodies.append(ExpenseParticipantBody(userId: userId, shares: shareWeight(of: userId)))
            }
        }
        return bodies
    }

    /// Each participant's share as the server will compute it, when it can be worked out.
    func preview(planCurrency: String, locale: Locale) -> [String: Int64]? {
        guard let total = convertedTotal(planCurrency: planCurrency, locale: locale),
              let bodies = participantBodies(planCurrency: planCurrency, locale: locale) else { return nil }
        return SplitPreview.shares(total: total.amountMinor, type: splitType, participants: bodies)
    }

    /// EXACT: what the typed amounts add up to (`nil` while one can't be read, or the sum doesn't fit).
    func exactSum(planCurrency: String, locale: Locale) -> Int64? {
        guard let bodies = participantBodies(planCurrency: planCurrency, locale: locale) else { return nil }
        var sum: Int64 = 0
        for body in bodies {
            let (next, overflow) = sum.addingReportingOverflow(body.amountMinor ?? 0)
            guard !overflow else { return nil }
            sum = next
        }
        return sum
    }

    // MARK: Comparing

    /// The parts that differ between `old` and this draft.
    func changedParts(from old: ExpenseDraft) -> Set<ExpenseDraftPart> {
        var parts: Set<ExpenseDraftPart> = []
        if title != old.title { parts.insert(.title) }
        if amountText != old.amountText || currency != old.currency || rateText != old.rateText { parts.insert(.money) }
        if paidBy != old.paidBy { parts.insert(.paidBy) }
        if splitType != old.splitType || participants != old.participants || exactTexts != old.exactTexts
            || shares != old.shares { parts.insert(.split) }
        if eventId != old.eventId { parts.insert(.event) }
        if receiptMediaId != old.receiptMediaId { parts.insert(.receipt) }
        return parts
    }

    /// Takes `part` as `other` has it.
    mutating func take(_ part: ExpenseDraftPart, from other: ExpenseDraft) {
        switch part {
        case .title:
            title = other.title
        case .money:
            amountText = other.amountText
            currency = other.currency
            rateText = other.rateText
            baseFx = other.baseFx
        case .paidBy:
            paidBy = other.paidBy
        case .split:
            splitType = other.splitType
            participants = other.participants
            exactTexts = other.exactTexts
            shares = other.shares
        case .event:
            eventId = other.eventId
        case .receipt:
            receiptMediaId = other.receiptMediaId
        }
    }

    // MARK: Checking

    func problems(planCurrency: String, locale: Locale) -> [ExpenseField: String] {
        var problems: [ExpenseField: String] = [:]
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            problems[.title] = String(localized: "Enter what it was for.")
        } else if trimmed.contains(where: \.isNewline) {
            problems[.title] = String(localized: "Use one line.")
        } else if trimmed.unicodeScalars.count > Self.maxTitleLength {
            problems[.title] = String(localized: "At most \(Self.maxTitleLength) characters.")
        }

        if let amountProblem = amountProblem(locale: locale) {
            problems[.amount] = amountProblem
        } else if needsRate(planCurrency: planCurrency) {
            if let rateProblem = rateProblem() {
                problems[.rate] = rateProblem
            } else if let original = original(locale: locale), let rate {
                switch FxConversion.result(original, rate: rate, to: planCurrency) {
                case .success: break
                case .failure(.tooLarge):
                    problems[.amount] = String(localized: "This amount is too large.")
                case .failure:
                    problems[.rate] = String(localized: "At this rate the amount is worth less than the smallest unit of \(planCurrency).")
                }
            }
        }

        if paidBy == nil {
            problems[.paidBy] = String(localized: "Choose who paid.")
        }
        if participants.isEmpty {
            problems[.participants] = String(localized: "Pick at least one person who shares this cost.")
        } else if let splitProblem = splitProblem(planCurrency: planCurrency, locale: locale) {
            problems[.split] = splitProblem
        }
        return problems
    }

    /// The body to send, once the draft has no problems.
    func body(planCurrency: String, locale: Locale, version: Int? = nil) -> ExpenseBody? {
        guard problems(planCurrency: planCurrency, locale: locale).isEmpty,
              let original = original(locale: locale), let paidBy,
              let participants = participantBodies(planCurrency: planCurrency, locale: locale) else { return nil }
        return ExpenseBody(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines), eventId: eventId, paidBy: paidBy,
            original: original, fx: fx(planCurrency: planCurrency), splitType: splitType,
            participants: participants, receiptMediaId: receiptMediaId, version: version)
    }

    private func amountProblem(locale: Locale) -> String? {
        do {
            let minor = try MoneyParser.minorUnits(from: amountText, currency: currency, locale: locale)
            if minor == 0 { return String(localized: "The amount must be more than 0.") }
            if minor > Self.maxAmountMinor { return String(localized: "This amount is too large.") }
            return nil
        } catch {
            return Self.message(for: error, currency: currency)
        }
    }

    private func rateProblem() -> String? {
        guard !rateText.trimmingCharacters(in: .whitespaces).isEmpty else {
            return String(localized: "Enter the exchange rate.")
        }
        do {
            _ = try ExchangeRate(userInput: rateText)
            return nil
        } catch {
            switch error {
            case .notPositive: return String(localized: "The rate must be more than 0.")
            case .tooManyDecimals: return String(localized: "At most \(ExchangeRate.maxDecimals) decimals.")
            case .tooLarge: return String(localized: "This rate is too large.")
            case .notADecimal: return String(localized: "Enter a rate like 0.0062.")
            }
        }
    }

    private func splitProblem(planCurrency: String, locale: Locale) -> String? {
        switch splitType {
        case .equal:
            return nil
        case .shares:
            let valid = participants.allSatisfy { (1...Self.maxShares).contains(shareWeight(of: $0)) }
            return valid ? nil : String(localized: "Shares go from 1 to \(Self.maxShares).")
        case .exact:
            guard let sum = exactSum(planCurrency: planCurrency, locale: locale) else {
                return String(localized: "Enter an amount for everyone (0 is fine).")
            }
            guard let total = convertedTotal(planCurrency: planCurrency, locale: locale) else { return nil }
            guard sum != total.amountMinor else { return nil }
            let formatter = MoneyFormatter(locale: locale)
            let typed = formatter.string(from: Money(amountMinor: sum, currency: planCurrency))
            return String(localized: "The amounts add up to \(typed), not \(formatter.string(from: total)).")
        }
    }

    private static func message(for error: MoneyParser.Failure, currency: String) -> String {
        switch error {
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
