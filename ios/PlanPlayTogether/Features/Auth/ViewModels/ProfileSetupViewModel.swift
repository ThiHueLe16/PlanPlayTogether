import Foundation
import Observation

/// After the first sign-in: pick a display name and a handle (both required), and optionally a photo.
///
/// Names and photo are saved in two steps, so a failing upload never stops the profile from being completed: the
/// screen then offers to try the photo again or skip it.
@MainActor
@Observable
final class ProfileSetupViewModel {
    enum Phase: Hashable, Sendable {
        case editing
        case saving
        /// Names are saved; the photo isn't.
        case avatarFailed(String)
    }

    private(set) var profile: AsyncState<UserProfile> = .idle
    var displayName = "" {
        didSet { if displayName != oldValue { displayNameProblem = nil } }
    }
    var handle = "" {
        didSet { if handle != oldValue { handleProblem = nil } }
    }
    private(set) var handleStatus: HandleStatus = .empty
    /// The picked photo, before it is uploaded.
    private(set) var avatarData: Data?
    /// The picked photo is still being read from the library; saving waits for it.
    private(set) var isLoadingPhoto = false
    private(set) var photoProblem: String?
    private(set) var phase: Phase = .editing
    private(set) var displayNameProblem: String?
    private(set) var handleProblem: String?
    /// A failure that belongs to no field.
    private(set) var saveProblem: String?
    /// Handle and display name are stored (the profile is complete); only the photo may be left.
    private(set) var namesSaved = false

    @ObservationIgnored private let repository: any ProfileSetupRepository
    @ObservationIgnored private let uploader: any MediaUploader
    @ObservationIgnored private let handleCheckDelay: Duration
    @ObservationIgnored private let onComplete: @MainActor () async -> Void
    @ObservationIgnored private let onSignOut: @MainActor () async -> Void
    /// Uploaded but not attached yet: a retry attaches it instead of uploading again (60 uploads per hour).
    @ObservationIgnored private var uploadedAvatarId: String?
    /// The handle the server answered `HANDLE_TAKEN` for: a late availability answer can't make it "available".
    @ObservationIgnored private var rejectedHandle: String?

    init(
        repository: any ProfileSetupRepository,
        uploader: any MediaUploader,
        handleCheckDelay: Duration = .milliseconds(400),
        onComplete: @escaping @MainActor () async -> Void,
        onSignOut: @escaping @MainActor () async -> Void
    ) {
        self.repository = repository
        self.uploader = uploader
        self.handleCheckDelay = handleCheckDelay
        self.onComplete = onComplete
        self.onSignOut = onSignOut
    }

    var isSaving: Bool { phase == .saving }

    var canSave: Bool {
        guard !isSaving, !isLoadingPhoto else { return false }
        if namesSaved { return true }
        return DisplayNameFormat.normalized(displayName) != nil && HandleFormat.normalized(handle) != nil
            && handleStatus != .taken
    }

    // MARK: Loading

    func load() async {
        profile = .loading
        do {
            let loaded = try await repository.loadProfile()
            if loaded.profileComplete {
                await onComplete()
                return
            }
            if displayName.isEmpty { displayName = loaded.displayName ?? "" }
            if handle.isEmpty { handle = loaded.handle ?? "" }
            profile = .loaded(loaded)
        } catch {
            if let presentation = ErrorPresentation(error) { profile = .failed(presentation) }
        }
    }

    // MARK: Handle check

    /// The view calls this whenever the handle changes (`.task(id:)` cancels the previous check), so the server is
    /// asked only once typing pauses.
    func checkHandle() async {
        guard !namesSaved else { return }
        let typed = handle
        guard !typed.trimmingCharacters(in: .whitespaces).isEmpty else {
            handleStatus = .empty
            return
        }
        guard let normalized = HandleFormat.normalized(typed) else {
            handleStatus = .invalid
            return
        }
        guard normalized != rejectedHandle else {
            handleStatus = .taken
            return
        }
        handleStatus = .checking
        do {
            try await Task.sleep(for: handleCheckDelay)
        } catch {
            return
        }
        let status: HandleStatus
        do {
            status = try await repository.checkHandle(normalized).available ? .available : .taken
        } catch {
            status = .unknown
        }
        // A newer keystroke (or the save's HANDLE_TAKEN) owns the status now.
        guard !Task.isCancelled, handle == typed, normalized != rejectedHandle else { return }
        handleStatus = status
    }

    // MARK: Avatar

    /// The view starts reading a picked photo; `setAvatar` or `photoFailedToLoad` ends it.
    func beginPhotoLoad() {
        guard !isSaving else { return }
        isLoadingPhoto = true
        photoProblem = nil
    }

    /// Whether the photo was taken (not while saving); the view shows a preview only then.
    @discardableResult
    func setAvatar(_ data: Data?) -> Bool {
        isLoadingPhoto = false
        guard !isSaving else { return false }
        avatarData = data
        uploadedAvatarId = nil
        photoProblem = nil
        if case .avatarFailed = phase { phase = .editing }
        return true
    }

    func photoFailedToLoad() {
        isLoadingPhoto = false
        photoProblem = String(localized: "This photo couldn't be loaded. Pick another one.")
    }

    // MARK: Saving

    func save() async {
        guard canSave else { return }
        phase = .saving
        saveProblem = nil
        if !namesSaved {
            guard await saveNames() else {
                phase = .editing
                return
            }
        }
        if let avatarData {
            if let problem = await saveAvatar(avatarData) {
                phase = .avatarFailed(problem)
                return
            }
        }
        phase = .editing
        await onComplete()
    }

    /// Finishes without the photo (after it failed to save).
    func skipAvatar() async {
        guard namesSaved, !isSaving else { return }
        await onComplete()
    }

    func signOut() async {
        await onSignOut()
    }

    private func saveNames() async -> Bool {
        guard let name = DisplayNameFormat.normalized(displayName), let handle = HandleFormat.normalized(handle) else {
            return false
        }
        do {
            _ = try await repository.saveNames(handle: handle, displayName: name)
            namesSaved = true
            return true
        } catch {
            showNameFailure(error)
            return false
        }
    }

    private func showNameFailure(_ error: APIError) {
        guard let server = error.serverError else {
            saveProblem = ErrorPresentation(error)?.message
            return
        }
        switch server.code {
        case .handleTaken:
            rejectedHandle = HandleFormat.normalized(handle)
            handleStatus = .taken
            handleProblem = String(localized: "Someone already has this handle. Try another one.")
        case .validationFailed where !server.fieldErrors.isEmpty:
            for fieldError in server.fieldErrors {
                switch fieldError.field {
                case "handle":
                    handleProblem = String(localized: "Use 3–30 letters, digits, “_” or “.”.")
                case "displayName":
                    displayNameProblem = String(localized: "This name contains characters that can't be used.")
                default:
                    saveProblem = server.message
                }
            }
        default:
            saveProblem = ErrorPresentation(error)?.message
        }
    }

    /// `nil` when the photo is saved, else what to tell the user.
    private func saveAvatar(_ data: Data) async -> String? {
        let mediaId: String
        if let uploadedAvatarId {
            mediaId = uploadedAvatarId
        } else {
            do {
                mediaId = try await uploader.upload(data, as: .avatar).mediaId
            } catch {
                return Self.message(for: error)
            }
            uploadedAvatarId = mediaId
        }
        do {
            _ = try await repository.setAvatar(mediaId: mediaId)
            self.avatarData = nil
            uploadedAvatarId = nil
            return nil
        } catch {
            if error.code == .mediaNotFound || error.code == .mediaNotReady {
                // Expired or unusable: the next try uploads again.
                uploadedAvatarId = nil
            }
            return ErrorPresentation(error)?.message ?? String(localized: "Your photo wasn't saved.")
        }
    }

    private static func message(for error: MediaUploadError) -> String {
        switch error {
        case .unreadableImage:
            String(localized: "This photo can't be read. Pick another one.")
        case .tooLarge:
            String(localized: "This photo is too large. Pick another one.")
        case .api(let apiError):
            ErrorPresentation(apiError)?.message ?? String(localized: "Your photo wasn't saved.")
        case .transport(let code):
            ErrorPresentation(APIError.transport(code))?.message ?? String(localized: "Your photo wasn't saved.")
        case .storageRejected, .slotExpired, .invalidSlot, .cancelled:
            String(localized: "Your photo wasn't saved.")
        }
    }
}
