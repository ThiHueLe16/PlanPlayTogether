import Foundation
import Observation

/// The expense form, for a new expense or an edit (contract §8).
/// - A new expense is sent once per form with an `Idempotency-Key`.
/// - An edit replaces the whole expense with the `version` it started from. When someone else changed it
///   meanwhile, their version is taken with the user's changed parts on top.
/// - In another currency the provider's rate is suggested; the user may always type their own.
@MainActor
@Observable
final class ExpenseFormViewModel {
    var draft: ExpenseDraft {
        didSet { clearServerProblems(changedFrom: oldValue) }
    }
    let context: PlanContext
    /// The expense as the form last loaded it (edit only).
    private(set) var expense: ExpenseDetail?
    /// Who can pay and take part: the active members (plus, on an edit, former members already in it).
    private(set) var members: AsyncState<[UserSummary]> = .idle
    private(set) var events: [ExpenseEventOption] = []
    /// My user id, once known ("You" in the lists; a new expense is paid by me).
    private(set) var myId: String?
    private(set) var suggestion: SuggestedRate?
    private(set) var isFetchingRate = false
    /// No suggested rate for this currency: the user types one.
    private(set) var noSuggestion = false
    private(set) var isUploadingReceipt = false
    private(set) var receiptProblem: String?
    private(set) var isSaving = false
    private(set) var saveProblem: String?
    private(set) var conflictNotice: String?
    private(set) var showsValidation = false
    private(set) var serverProblems: [ExpenseField: String] = [:]

    @ObservationIgnored private let services: ExpenseServices
    @ObservationIgnored private let locale: Locale
    @ObservationIgnored private let idempotencyKey: IdempotencyKey
    @ObservationIgnored private let onSaved: @MainActor (ExpenseDetail) async -> Void
    @ObservationIgnored private var rateRequest = 0
    @ObservationIgnored private var defaultParticipants: Set<String> = []
    /// The form as it started (a new expense): leaving with anything changed asks first.
    @ObservationIgnored private let initialDraft: ExpenseDraft?

    init(
        mode: ExpenseFormMode,
        context: PlanContext,
        services: ExpenseServices,
        locale: Locale = .autoupdatingCurrent,
        idempotencyKey: IdempotencyKey = IdempotencyKey(),
        onSaved: @escaping @MainActor (ExpenseDetail) async -> Void
    ) {
        self.context = context
        self.services = services
        self.locale = locale
        self.idempotencyKey = idempotencyKey
        self.onSaved = onSaved
        switch mode {
        case .create(let eventId):
            let empty = ExpenseDraft(planCurrency: context.currency, me: nil, eventId: eventId)
            initialDraft = empty
            draft = empty
        case .edit(let expense):
            initialDraft = nil
            self.expense = expense
            draft = ExpenseDraft(expense: expense)
        }
    }

    var isEditing: Bool { expense != nil }
    var planCurrency: String { context.currency }
    var needsRate: Bool { draft.needsRate(planCurrency: planCurrency) }

    /// Someone in it has left the plan: only the title, event and receipt may change (contract §8).
    var isMoneyLocked: Bool { expense?.involvesFormerMember ?? false }

    /// I'm the only one in the plan and in this expense (no other member, guest or former member): the form hides
    /// "Paid by" and "Shared by", since I paid it and it is all mine (the draft already says so). Unknown until the
    /// members and my id are loaded.
    var isSolo: Bool {
        guard let members = members.value, members.count == 1, let myId else { return false }
        // EXACT keeps its section: an old expense's amount could no longer match the total with nothing to fix it.
        return members[0].id == myId && draft.paidBy == myId && draft.participants == [myId]
            && draft.splitType != .exact
    }

    var convertedTotal: Money? { draft.convertedTotal(planCurrency: planCurrency, locale: locale) }
    var preview: [String: Int64]? { draft.preview(planCurrency: planCurrency, locale: locale) }
    var exactSum: Int64? { draft.exactSum(planCurrency: planCurrency, locale: locale) }

    var hasChanges: Bool {
        let base = expense.map { ExpenseDraft(expense: $0) } ?? initialDraft
        guard let base else { return false }
        // A new expense's payer and participants are filled in once members load: not a change by the user.
        var parts = draft.changedParts(from: base)
        if expense == nil, base.paidBy == nil, draft.paidBy == myId { parts.remove(.paidBy) }
        if expense == nil, base.participants.isEmpty, draft.participants == defaultParticipants,
           draft.exactTexts.isEmpty, draft.shares.isEmpty, draft.splitType == base.splitType {
            parts.remove(.split)
        }
        return !parts.isEmpty
    }

    func problem(for field: ExpenseField) -> String? {
        serverProblems[field] ?? (showsValidation ? currentProblems[field] : nil)
    }

    private var currentProblems: [ExpenseField: String] {
        draft.problems(planCurrency: planCurrency, locale: locale)
    }

    // MARK: Loading

    /// Members, events, who I am (a new expense is paid by me and shared by everyone) and the suggested rate.
    func start() async {
        async let membersDone: Void = loadMembers()
        async let eventsDone: Void = loadEvents()
        _ = await (membersDone, eventsDone)
        if needsRate, draft.rateText.isEmpty {
            await fetchSuggestion()
        }
    }

    func loadMembers() async {
        if members.value == nil { members = .loading }
        do {
            let active = try await services.repository.members(planId: context.planId)
                .filter { $0.status == .active }.map(\.user)
            // Former members already in the expense stay visible (and can't be picked again).
            let involved = (expense?.splits.map(\.user) ?? []) + [expense?.summary.paidBy].compactMap { $0 }
            let activeIds = Set(active.map(\.id))
            var former: [UserSummary] = []
            for user in involved where !activeIds.contains(user.id) && !former.contains(where: { $0.id == user.id }) {
                former.append(user)
            }
            members = .loaded(active + former)
            defaultParticipants = activeIds
            if myId == nil { myId = try? await services.currentUser.userId() }
            if expense == nil, draft.participants.isEmpty, draft.paidBy == nil {
                draft.paidBy = myId.flatMap { activeIds.contains($0) ? $0 : nil }
                draft.participants = activeIds
            }
        } catch {
            guard members.value == nil, let presentation = ErrorPresentation(error) else { return }
            members = .failed(presentation)
        }
    }

    private func loadEvents() async {
        events = (try? await services.repository.eventOptions(planId: context.planId)) ?? []
    }

    // MARK: Editing

    func setCurrency(_ currency: String) async {
        guard currency != draft.currency else { return }
        draft.currency = currency
        draft.rateText = ""
        draft.baseFx = nil
        suggestion = nil
        noSuggestion = false
        if needsRate { await fetchSuggestion() }
    }

    /// Asks the provider for today's rate and fills it in (the user may change it).
    func fetchSuggestion() async {
        guard needsRate else { return }
        rateRequest += 1
        let request = rateRequest
        let from = draft.currency
        let typedBefore = draft.rateText
        isFetchingRate = true
        defer { if request == rateRequest { isFetchingRate = false } }
        do {
            let answer = try await services.repository.suggestedRate(from: from, to: planCurrency)
            guard request == rateRequest, draft.currency == from else { return }
            suggestion = answer
            noSuggestion = answer == nil
            // A rate the user typed while waiting stays: theirs always wins.
            if let answer, draft.rateText == typedBefore { useSuggestion(answer) }
        } catch {
            guard request == rateRequest else { return }
            noSuggestion = true
        }
    }

    func useSuggestion(_ rate: SuggestedRate) {
        draft.rateText = rate.rate.string
        draft.baseFx = FxSnapshot(rate: rate.rate, source: .suggested, asOf: rate.asOf)
    }

    func toggleParticipant(_ userId: String) {
        if draft.participants.contains(userId) {
            draft.participants.remove(userId)
        } else if isActive(userId) {
            draft.participants.insert(userId)
        }
    }

    func setShares(_ shares: Int, for userId: String) {
        draft.shares[userId] = min(max(shares, 1), ExpenseDraft.maxShares)
    }

    func setExactText(_ text: String, for userId: String) {
        draft.exactTexts[userId] = text
    }

    /// EXACT: the participants' amounts start from the equal split, so only differences need typing.
    func setSplitType(_ type: SplitType) {
        guard type != draft.splitType else { return }
        if type == .exact, let total = convertedTotal {
            let equal = draft.participants.map { ExpenseParticipantBody(userId: $0) }
            if let shares = SplitPreview.shares(total: total.amountMinor, type: .equal, participants: equal) {
                for (userId, share) in shares where (draft.exactTexts[userId] ?? "").isEmpty {
                    draft.exactTexts[userId] = AmountFieldText.plain(Money(amountMinor: share, currency: planCurrency))
                }
            }
        }
        draft.splitType = type
    }

    func isActive(_ userId: String) -> Bool {
        guard let members = members.value else { return false }
        return members.contains { $0.id == userId && !$0.isFormerMember }
            && (expense?.splits.first { $0.user.id == userId }?.user.isFormerMember != true)
    }

    // MARK: Receipt

    /// The picked photo couldn't be read.
    func receiptUnreadable() {
        receiptProblem = String(localized: "This photo couldn't be read. Try another one.")
    }

    func attachReceipt(file: URL) async {
        isUploadingReceipt = true
        receiptProblem = nil
        defer {
            isUploadingReceipt = false
            try? FileManager.default.removeItem(at: file)
        }
        do {
            let media = try await services.uploader.upload(fileAt: file, as: .receipt)
            draft.receiptMediaId = media.mediaId
        } catch {
            receiptProblem = PhotoUploadProblem.message(for: error)
        }
    }

    func removeReceipt() {
        draft.receiptMediaId = nil
        receiptProblem = nil
    }

    /// The receipt shown is the saved one (its URL is known), not one just picked.
    var showsSavedReceipt: Bool {
        guard let saved = expense?.receiptMediaId else { return false }
        return draft.receiptMediaId == saved
    }

    // MARK: Saving

    func save() async {
        guard !isSaving else { return }
        showsValidation = true
        saveProblem = nil
        guard currentProblems.isEmpty,
              let body = draft.body(planCurrency: planCurrency, locale: locale, version: expense?.summary.version)
        else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let saved: ExpenseDetail
            if let expense {
                saved = try await services.repository.updateExpense(id: expense.id, body)
            } else {
                saved = try await services.repository.createExpense(
                    planId: context.planId, body, idempotencyKey: idempotencyKey)
            }
            conflictNotice = nil
            await onSaved(saved)
        } catch where error.code == .versionConflict {
            if let expense { await rebaseOnLatest(of: expense) }
        } catch where error.code == .idempotencyKeyReused {
            // An earlier try went through, with what the form said then, and the form has changed since:
            // the user must see that what was saved isn't what the form shows now.
            saveProblem = String(localized: "An earlier try already added this expense, with the values the form had then. Close the form and check it in the list; edit it there if needed.")
        } catch {
            await show(error)
        }
    }

    /// Someone saved the expense first: their version becomes the base, the parts this form really changes keep
    /// the user's values, and the user checks and saves again.
    private func rebaseOnLatest(of old: ExpenseDetail) async {
        let latest: ExpenseDetail
        do {
            latest = try await services.repository.expense(id: old.id)
        } catch {
            saveProblem = error.code == .expenseNotFound
                ? String(localized: "This expense was deleted meanwhile.")
                : String(localized: "Someone else changed this expense meanwhile, and it couldn't be reloaded. Try again.")
            return
        }
        var merged = ExpenseDraft(expense: latest)
        for part in draft.changedParts(from: ExpenseDraft(expense: old)) {
            merged.take(part, from: draft)
        }
        expense = latest
        draft = merged
        conflictNotice = String(localized: "Someone else changed this expense meanwhile. The form now shows their version with your changes on top: check it and save again.")
    }

    private func clearServerProblems(changedFrom old: ExpenseDraft) {
        let parts = draft.changedParts(from: old)
        if parts.contains(.title) { serverProblems[.title] = nil }
        if parts.contains(.money) {
            for field in [ExpenseField.amount, .currency, .rate, .split] { serverProblems[field] = nil }
        }
        if parts.contains(.paidBy) { serverProblems[.paidBy] = nil }
        if parts.contains(.split) {
            serverProblems[.split] = nil
            serverProblems[.participants] = nil
        }
        if parts.contains(.event) { serverProblems[.event] = nil }
        if parts.contains(.receipt) { serverProblems[.receipt] = nil }
    }

    private func show(_ error: APIError) async {
        guard let server = error.serverError else {
            saveProblem = ErrorPresentation(error)?.message
            return
        }
        switch server.code {
        case .validationFailed where !server.fieldErrors.isEmpty:
            for fieldError in server.fieldErrors {
                if let field = ExpenseField(serverField: fieldError.field) {
                    serverProblems[field] = fieldError.message
                } else {
                    saveProblem = server.message
                }
            }
        case .splitSumMismatch:
            serverProblems[.split] = String(localized: "The amounts must add up to the total in \(planCurrency).")
        case .noParticipants:
            serverProblems[.participants] = String(localized: "Pick at least one person who shares this cost.")
        case .participantNotMember:
            serverProblems[.participants] = String(localized: "Someone picked is no longer a member of the plan.")
            await reloadMembersDroppingFormer()
        case .fxRateRequired, .currencyMismatch:
            serverProblems[.rate] = server.message
        case .amountTooSmall:
            serverProblems[.rate] = String(localized: "At this rate the amount is worth less than the smallest unit of \(planCurrency).")
        case .eventNotFound:
            serverProblems[.event] = String(localized: "This event was deleted. Pick another one, or none.")
            await loadEvents()
        case .mediaNotFound, .mediaNotReady:
            serverProblems[.receipt] = String(localized: "The receipt couldn't be attached. Pick it again.")
        case .expenseHasFormerMember:
            saveProblem = String(localized: "Someone in this expense has left the plan: only the title, event and receipt can change.")
        case .expenseNotFound:
            saveProblem = String(localized: "This expense was deleted meanwhile.")
        case .forbidden:
            saveProblem = String(localized: "Only the person who added it, the one who paid or the plan's owner can change it.")
        case .notPlanMember, .planNotFound:
            saveProblem = String(localized: "This plan was deleted, or you're no longer a member.")
        default:
            saveProblem = ErrorPresentation(error)?.message
        }
    }

    private func reloadMembersDroppingFormer() async {
        let problem = serverProblems[.participants]
        await loadMembers()
        let active = Set((members.value ?? []).filter { !$0.isFormerMember }.map(\.id))
        if let activeMembers = members.value, !activeMembers.isEmpty, !isMoneyLocked {
            draft.participants = draft.participants.intersection(active)
            if let paidBy = draft.paidBy, !active.contains(paidBy) { draft.paidBy = nil }
        }
        serverProblems[.participants] = problem   // keep saying why the list changed
    }
}
