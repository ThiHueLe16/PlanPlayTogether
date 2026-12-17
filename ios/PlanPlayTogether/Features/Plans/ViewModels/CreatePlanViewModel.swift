import Foundation
import Observation

/// The "New plan" form: title, dates, currency, optionally destination, description and a cover photo.
@MainActor
@Observable
final class CreatePlanViewModel {
    var draft: PlanDraft {
        didSet { clearServerProblems(changedFrom: oldValue) }
    }
    private(set) var coverData: Data?
    private(set) var isLoadingCover = false
    private(set) var isSaving = false
    /// Shown below the form when no field is to blame.
    private(set) var saveProblem: String?
    /// The draft's own problems appear only after the first "Create"; the server's always.
    private(set) var showsValidation = false
    private(set) var serverProblems: [PlanField: String] = [:]

    @ObservationIgnored private let repository: any PlansRepository
    @ObservationIgnored private let uploader: any MediaUploader
    @ObservationIgnored private let onCreated: @MainActor (PlanDetail) async -> Void
    @ObservationIgnored private let onAlreadyCreated: @MainActor () async -> Void
    /// One per form: every retry of this create sends it, so a lost answer never makes a second plan.
    @ObservationIgnored private let idempotencyKey: IdempotencyKey
    /// Uploaded but not attached: a retry attaches it instead of uploading again.
    @ObservationIgnored private var uploadedCoverId: String?

    init(
        repository: any PlansRepository,
        uploader: any MediaUploader,
        today: CalendarDate = CalendarDate(Date()),
        locale: Locale = .current,
        idempotencyKey: IdempotencyKey = IdempotencyKey(),
        onCreated: @escaping @MainActor (PlanDetail) async -> Void,
        onAlreadyCreated: @escaping @MainActor () async -> Void
    ) {
        self.repository = repository
        self.uploader = uploader
        self.onCreated = onCreated
        self.onAlreadyCreated = onAlreadyCreated
        self.idempotencyKey = idempotencyKey
        let localCurrency = locale.currency?.identifier
        draft = PlanDraft(
            startDate: today,
            currency: localCurrency.flatMap { CurrencyMinorUnits.isSupported($0) ? $0 : nil } ?? "EUR")
    }

    var canSave: Bool { !isSaving && !isLoadingCover }

    /// The end date follows a start date moved past it, so the range stays valid.
    func setStartDate(_ date: CalendarDate) {
        draft.startDate = date
        if draft.endDate < date { draft.endDate = date }
    }

    func problem(for field: PlanField) -> String? {
        serverProblems[field] ?? (showsValidation ? draft.problems[field] : nil)
    }

    // MARK: Cover

    func beginCoverLoad() {
        guard !isSaving else { return }
        isLoadingCover = true
    }

    @discardableResult
    func setCover(_ data: Data?) -> Bool {
        isLoadingCover = false
        guard !isSaving else { return false }
        coverData = data
        uploadedCoverId = nil
        serverProblems[.coverMediaId] = nil
        return true
    }

    func coverFailedToLoad() {
        isLoadingCover = false
        serverProblems[.coverMediaId] = String(localized: "This photo couldn't be loaded. Pick another one.")
    }

    // MARK: Saving

    func save() async {
        guard canSave else { return }
        showsValidation = true
        saveProblem = nil
        guard draft.problems.isEmpty else { return }
        isSaving = true
        defer { isSaving = false }

        var coverId: String?
        if let coverData {
            guard let id = await uploadCover(coverData) else { return }
            coverId = id
        }
        guard let body = draft.body(coverMediaId: coverId) else { return }
        do {
            let plan = try await repository.createPlan(body, idempotencyKey: idempotencyKey)
            uploadedCoverId = nil
            await onCreated(plan)
        } catch where error.code == .idempotencyKeyReused {
            // An earlier try of this form did create the plan (its answer was lost), then the form changed.
            await onAlreadyCreated()
        } catch {
            show(error)
        }
    }

    private func uploadCover(_ data: Data) async -> String? {
        if let uploadedCoverId { return uploadedCoverId }
        do {
            let id = try await uploader.upload(data, as: .planCover).mediaId
            uploadedCoverId = id
            return id
        } catch {
            serverProblems[.coverMediaId] = switch error {
            case .unreadableImage: String(localized: "This photo can't be read. Pick another one.")
            case .tooLarge: String(localized: "This photo is too large. Pick another one.")
            case .api(let apiError): ErrorPresentation(apiError)?.message ?? String(localized: "The cover wasn't uploaded.")
            default: String(localized: "The cover wasn't uploaded. Try again, or remove it.")
            }
            return nil
        }
    }

    /// An edit answers the server's complaint about that field only (a refused cover stays refused).
    private func clearServerProblems(changedFrom old: PlanDraft) {
        let changed: [(PlanField, Bool)] = [
            (.title, old.title != draft.title), (.destination, old.destination != draft.destination),
            (.description, old.description != draft.description),
            (.startDate, old.startDate != draft.startDate),
            (.endDate, old.endDate != draft.endDate || old.startDate != draft.startDate),
            (.currency, old.currency != draft.currency),
        ]
        for (field, didChange) in changed where didChange {
            serverProblems[field] = nil
        }
    }

    private func show(_ error: APIError) {
        guard let server = error.serverError else {
            saveProblem = ErrorPresentation(error)?.message
            return
        }
        switch server.code {
        case .validationFailed where !server.fieldErrors.isEmpty:
            for fieldError in server.fieldErrors {
                if let field = PlanField(rawValue: fieldError.field) {
                    serverProblems[field] = fieldError.message
                } else {
                    saveProblem = server.message
                }
            }
        case .mediaNotFound, .mediaNotReady:
            // The upload expired or can't be used: the next try uploads the photo again.
            uploadedCoverId = nil
            serverProblems[.coverMediaId] = String(localized: "The cover couldn't be used. Try again.")
        default:
            saveProblem = ErrorPresentation(error)?.message
        }
    }
}
