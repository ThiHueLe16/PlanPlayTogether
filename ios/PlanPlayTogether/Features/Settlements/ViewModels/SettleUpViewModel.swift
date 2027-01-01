import Foundation
import Observation

/// "Settle up": I tell the person I owe that I paid them, with a screenshot as proof (contract §8). The amount starts
/// at the whole debt and may be less, never more. Sent once per sheet with an `Idempotency-Key`; the balance only
/// changes once they confirm it.
@MainActor
@Observable
final class SettleUpViewModel {
    var draft: SettlementDraft {
        didSet { clearServerProblems(changedFrom: oldValue) }
    }
    let context: PlanContext
    /// The person I paid.
    let creditor: UserSummary
    /// What I owe them: the most the payment may be. Lowered when the server says the debt shrank.
    private(set) var owed: Money
    private(set) var isUploadingProof = false
    private(set) var proofProblem: String?
    private(set) var isSending = false
    private(set) var sendProblem: String?
    private(set) var showsValidation = false
    private(set) var serverProblems: [SettlementField: String] = [:]

    @ObservationIgnored private let services: SettlementServices
    @ObservationIgnored private let locale: Locale
    @ObservationIgnored private let idempotencyKey: IdempotencyKey
    @ObservationIgnored private let initialDraft: SettlementDraft
    @ObservationIgnored private let onDone: @MainActor (_ notice: String?) async -> Void

    /// - Parameters:
    ///   - owed: what I owe `creditor` (its magnitude is used).
    ///   - onDone: the sheet should close; `notice` says what happened when it isn't simply "sent".
    init(
        context: PlanContext,
        creditor: UserSummary,
        owed: Money,
        services: SettlementServices,
        locale: Locale = .autoupdatingCurrent,
        idempotencyKey: IdempotencyKey = IdempotencyKey(),
        onDone: @escaping @MainActor (_ notice: String?) async -> Void
    ) {
        self.context = context
        self.creditor = creditor
        self.owed = owed.magnitude
        self.services = services
        self.locale = locale
        self.idempotencyKey = idempotencyKey
        self.onDone = onDone
        let draft = SettlementDraft(owed: owed)
        initialDraft = draft
        self.draft = draft
    }

    var hasChanges: Bool { draft != initialDraft }

    func problem(for field: SettlementField) -> String? {
        serverProblems[field] ?? (showsValidation ? currentProblems[field] : nil)
    }

    private var currentProblems: [SettlementField: String] {
        draft.problems(owed: owed, locale: locale)
    }

    // MARK: Proof

    /// The picked photo couldn't be read.
    func proofUnreadable() {
        proofProblem = String(localized: "This photo couldn't be read. Try another one.")
    }

    func attachProof(file: URL) async {
        isUploadingProof = true
        proofProblem = nil
        defer {
            isUploadingProof = false
            try? FileManager.default.removeItem(at: file)
        }
        do {
            let media = try await services.uploader.upload(fileAt: file, as: .proof)
            draft.proofMediaId = media.mediaId
        } catch {
            proofProblem = PhotoUploadProblem.message(for: error)
        }
    }

    func removeProof() {
        draft.proofMediaId = nil
        proofProblem = nil
    }

    // MARK: Sending

    func send() async {
        guard !isSending, !isUploadingProof else { return }
        showsValidation = true
        sendProblem = nil
        guard currentProblems.isEmpty,
              let body = draft.body(toUserId: creditor.id, owed: owed, locale: locale) else { return }
        isSending = true
        defer { isSending = false }
        do {
            _ = try await services.repository.create(planId: context.planId, body, idempotencyKey: idempotencyKey)
            await onDone(nil)
        } catch where error.code == .settlementAlreadyPending {
            await onDone(String(localized: "A payment between you and \(creditor.name) is already waiting for confirmation."))
        } catch where error.code == .idempotencyKeyReused {
            // An earlier try went through with what the form said then; the form has changed since.
            sendProblem = String(localized: "An earlier try already sent this payment, with the values the form had then. Close the form and check it in Payments.")
        } catch {
            show(error)
        }
    }

    private func show(_ error: APIError) {
        guard let server = error.serverError else {
            sendProblem = ErrorPresentation(error)?.message
            return
        }
        switch server.code {
        case .validationFailed where !server.fieldErrors.isEmpty:
            for fieldError in server.fieldErrors {
                if let field = SettlementField(serverField: fieldError.field) {
                    serverProblems[field] = fieldError.message
                } else {
                    sendProblem = server.message
                }
            }
        case .settlementExceedsBalance:
            guard let owedMinor = server.details?["owedMinor"]?.int64Value, owedMinor >= 0 else {
                serverProblems[.amount] = server.message
                return
            }
            let newOwed = Money(amountMinor: owedMinor, currency: owed.currency)
            owed = newOwed
            if newOwed.isZero {
                serverProblems[.amount] = String(localized: "You don't owe \(creditor.name) anything any more.")
            } else {
                let most = MoneyFormatter(locale: locale).string(from: newOwed)
                serverProblems[.amount] = String(localized: "The balance changed meanwhile: you owe \(creditor.name) \(most) at most now.")
            }
        case .requestInProgress:
            sendProblem = String(localized: "An earlier try is still being sent. Try again in a moment.")
        case .participantNotMember:
            sendProblem = String(localized: "\(creditor.name) is no longer a member of the plan.")
        case .guestCannotSettle:
            sendProblem = String(localized: "\(creditor.name) hasn't joined yet. Invite them to settle up.")
        case .currencyMismatch:
            serverProblems[.amount] = String(localized: "Payments are in the plan's currency, \(context.currency).")
        case .mediaNotFound, .mediaNotReady:
            draft.proofMediaId = nil
            serverProblems[.proof] = String(localized: "The screenshot couldn't be attached. Pick it again.")
        case .notPlanMember, .planNotFound, .planPurged:
            sendProblem = SettlementProblems.unavailable.message
        default:
            sendProblem = ErrorPresentation(error)?.message
        }
    }

    private func clearServerProblems(changedFrom old: SettlementDraft) {
        if draft.amountText != old.amountText { serverProblems[.amount] = nil }
        if draft.proofMediaId != old.proofMediaId, draft.proofMediaId != nil { serverProblems[.proof] = nil }
        if draft.note != old.note { serverProblems[.note] = nil }
    }
}
