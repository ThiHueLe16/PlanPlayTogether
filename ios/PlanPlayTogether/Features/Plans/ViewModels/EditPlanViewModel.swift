import Foundation
import Observation

/// The owner's "Edit plan" form. Sends only what changed, with the version it started from; when someone else
/// changed the plan meanwhile, their version is taken and the user's own edits are kept on top of it.
@MainActor
@Observable
final class EditPlanViewModel {
    var draft: PlanDraft {
        didSet { clearServerProblems(changedFrom: oldValue) }
    }
    /// The plan as the form last loaded it: what the changes are measured against.
    private(set) var plan: PlanDetail
    private(set) var cover: CoverEdit = .keep
    private(set) var isLoadingCover = false
    private(set) var isSaving = false
    /// Shown below the form when no field is to blame.
    private(set) var saveProblem: String?
    /// Says the form now shows someone else's newer version (after a conflict).
    private(set) var conflictNotice: String?
    private(set) var showsValidation = false
    private(set) var serverProblems: [PlanField: String] = [:]

    @ObservationIgnored private let settings: any PlanSettingsRepository
    @ObservationIgnored private let plans: any PlansRepository
    @ObservationIgnored private let uploader: any MediaUploader
    @ObservationIgnored private let onSaved: @MainActor (PlanDetail) async -> Void
    @ObservationIgnored private let onRebased: @MainActor (PlanDetail) -> Void
    /// Uploaded but not attached: a retry attaches it instead of uploading again.
    @ObservationIgnored private var uploadedCoverId: String?

    init(
        plan: PlanDetail,
        settings: any PlanSettingsRepository,
        plans: any PlansRepository,
        uploader: any MediaUploader,
        onSaved: @escaping @MainActor (PlanDetail) async -> Void,
        onRebased: @escaping @MainActor (PlanDetail) -> Void = { _ in }
    ) {
        self.plan = plan
        self.settings = settings
        self.plans = plans
        self.uploader = uploader
        self.onSaved = onSaved
        self.onRebased = onRebased
        draft = PlanDraft(plan: plan)
    }

    var canSave: Bool { !isSaving && !isLoadingCover }

    var hasChanges: Bool {
        cover != .keep || !UpdatePlanBody(from: plan, to: draft).isEmpty
    }

    /// The cover on screen is the plan's current one.
    var showsCurrentCover: Bool { cover == .keep && plan.coverUrl != nil }

    /// The plan will have a cover: its current one, or a newly picked photo.
    var hasCover: Bool {
        if case .replace = cover { return true }
        return showsCurrentCover
    }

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

    /// A newly picked photo. `false` when the form is saving and the photo was ignored.
    @discardableResult
    func replaceCover(with data: Data) -> Bool {
        guard !isSaving else {
            isLoadingCover = false
            return false
        }
        setCover(.replace(data))
        return true
    }

    /// No cover at all (or back to none, when the plan had none and a picked photo is dropped).
    func removeCover() {
        guard !isSaving else { return }
        setCover(plan.coverUrl == nil ? .keep : .remove)
    }

    /// Back to the plan's current cover.
    func keepCover() {
        guard !isSaving else { return }
        setCover(.keep)
    }

    func coverFailedToLoad() {
        isLoadingCover = false
        serverProblems[.coverMediaId] = String(localized: "This photo couldn't be loaded. Pick another one.")
    }

    private func setCover(_ edit: CoverEdit) {
        isLoadingCover = false
        cover = edit
        uploadedCoverId = nil
        serverProblems[.coverMediaId] = nil
    }

    // MARK: Saving

    func save() async {
        guard canSave else { return }
        showsValidation = true
        saveProblem = nil
        guard draft.problems.isEmpty else { return }
        isSaving = true
        defer { isSaving = false }

        let coverPatch: PatchValue<String>
        switch cover {
        case .keep: coverPatch = .unchanged
        case .remove: coverPatch = .clear
        case .replace(let data):
            guard let id = await uploadCover(data) else { return }
            coverPatch = .set(id)
        }
        let body = UpdatePlanBody(from: plan, to: draft, cover: coverPatch)
        guard !body.isEmpty else {
            await onSaved(plan)
            return
        }
        do {
            let updated = try await settings.updatePlan(id: plan.id, body)
            uploadedCoverId = nil
            conflictNotice = nil
            await onSaved(updated)
        } catch where error.code == .versionConflict {
            await rebaseOnLatest()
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
            serverProblems[.coverMediaId] = CoverUploadProblem.message(for: error)
            return nil
        }
    }

    /// Someone saved the plan first: their version becomes the base (and goes to the screens below), the fields
    /// this form really changes keep the user's values, and the user checks and saves again.
    private func rebaseOnLatest() async {
        let latest: PlanDetail
        do {
            latest = try await plans.plan(id: plan.id)
        } catch {
            saveProblem = String(localized: "Someone else changed this plan meanwhile, and it couldn't be reloaded. Try again.")
            return
        }
        var merged = PlanDraft(plan: latest)
        // Measured like a save: a field edited only by spaces isn't mine to keep over theirs.
        for field in UpdatePlanBody(from: plan, to: draft).changedFields {
            merged.take(field, from: draft)
        }
        plan = latest
        onRebased(latest)
        draft = merged
        if cover == .remove, latest.coverUrl == nil { cover = .keep }
        conflictNotice = String(localized: "Someone else changed this plan meanwhile. The form now shows their version with your changes on top: check it and save again.")
    }

    private func clearServerProblems(changedFrom old: PlanDraft) {
        for field in draft.fieldsAnsweringProblems(since: old) {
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
        case .eventOutsidePlanDates:
            let count = server.details?["eventIds"]?.arrayValue?.count ?? 0
            serverProblems[.endDate] = count == 1
                ? String(localized: "An event is planned outside these dates. Move it first, or keep the dates.")
                : String(localized: "Some events are planned outside these dates. Move them first, or keep the dates.")
        case .planCurrencyLocked:
            serverProblems[.currency] = String(localized: "The currency can't change once the plan has expenses or payments.")
        case .mediaNotFound, .mediaNotReady:
            uploadedCoverId = nil
            serverProblems[.coverMediaId] = String(localized: "The cover couldn't be used. Try again.")
        case .forbidden:
            saveProblem = String(localized: "Only the plan's owner can edit it.")
        case .notPlanMember, .planNotFound:
            saveProblem = String(localized: "This plan was deleted, or you're no longer a member.")
        default:
            saveProblem = ErrorPresentation(error)?.message
        }
    }
}
