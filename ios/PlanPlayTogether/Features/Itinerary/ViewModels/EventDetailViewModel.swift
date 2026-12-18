import Foundation
import Observation

/// One event: its details, who's going (and whether I am), its photos; editing and deleting it.
@MainActor
@Observable
final class EventDetailViewModel {
    let eventId: String
    let context: PlanContext
    private(set) var detail: AsyncState<EventDetail> = .idle
    /// My user id, once known: who I am decides "I'm going" and what I may delete.
    private(set) var myId: String?
    private(set) var isChangingGoing = false
    private(set) var isDeleting = false
    /// Set once I deleted the event (the screen closes).
    private(set) var deletion: EventDeletionResult?
    /// Someone else deleted the event meanwhile (the screen closes).
    private(set) var isGone = false
    /// Picked photos not attached yet (waiting, uploading or failed).
    private(set) var pendingPhotos: [PendingPhoto] = []
    /// Why the failed photos can't be tried again (the event is full or gone): only discarding is offered.
    private(set) var photosBlocked: String?
    private(set) var deletingPhotoIds: Set<String> = []
    /// A refused change (alert).
    var problem: String?

    /// Opened from a list, a deleted event closes the screen; opened from an old link, the screen says so.
    @ObservationIgnored private let closesWhenGone: Bool
    @ObservationIgnored private let repository: any ItineraryRepository
    @ObservationIgnored private let currentUser: any CurrentUserProvider
    @ObservationIgnored private let uploader: any MediaUploader
    @ObservationIgnored private let realtime: (any RealtimeClient)?
    @ObservationIgnored private let refresher = CoalescedRefresh()
    @ObservationIgnored private let onChanged: @MainActor () -> Void
    @ObservationIgnored private var isUploading = false
    /// Bumped by every load and local change: an older answer that arrives later is dropped.
    @ObservationIgnored private var generation = 0

    /// - Parameters:
    ///   - realtime: change signals; without it the event only refreshes when asked.
    ///   - onChanged: something the itinerary lists changed (times, who's going, photo count).
    init(
        eventId: String,
        context: PlanContext,
        repository: any ItineraryRepository,
        currentUser: any CurrentUserProvider,
        uploader: any MediaUploader,
        realtime: (any RealtimeClient)? = nil,
        closesWhenGone: Bool = true,
        onChanged: @escaping @MainActor () -> Void = {}
    ) {
        self.closesWhenGone = closesWhenGone
        self.eventId = eventId
        self.context = context
        self.repository = repository
        self.currentUser = currentUser
        self.uploader = uploader
        self.realtime = realtime
        self.onChanged = onChanged
    }

    // MARK: Reading

    func load() async {
        async let detailDone: Void = loadDetail()
        async let meDone: Void = loadMe()
        _ = await (detailDone, meDone)
    }

    /// Refetches the event when it changed (or its expenses), and after every (re)subscription for
    /// what was missed meanwhile; a deleted event then closes the screen. Returns when the calling task is
    /// cancelled or the subscription is refused.
    func followActivity() async {
        guard let realtime else { return }
        let stream = await realtime.subscribe(PlanTopics.activity(planId: context.planId))
        do {
            for try await event in stream {
                guard !isGone, deletion == nil else { return }
                switch event {
                case .subscribed:
                    break   // even during the first load, whose answer may predate the subscription
                case .message(let data):
                    guard let signal = PlanActivity.decode(data), concerns(signal) else { continue }
                }
                Task { await refresher.run { await self.load() } }
            }
        } catch {
            // Refused (no longer a member) or signed out: the next load says so.
        }
    }

    /// A change to this event, or to the plan's expenses (its total), also one I made on another device.
    private func concerns(_ signal: PlanActivity) -> Bool {
        switch signal.type {
        case .eventChanged:
            return signal.entityId == nil || signal.entityId?.lowercased() == eventId.lowercased()
        case .expenseChanged, .planDeleted:
            return true
        default:
            return false
        }
    }

    /// `nil` until both the event and my id are known.
    var isGoing: Bool? {
        guard let event = detail.value, let myId else { return nil }
        return event.isGoing(myId)
    }

    /// The event's creator and the plan's owner may delete it.
    var canDelete: Bool {
        guard let event = detail.value else { return false }
        return context.isOwner || event.createdBy.id == myId
    }

    /// The uploader and the plan's owner may delete a photo.
    func canDelete(_ photo: EventPhoto) -> Bool {
        context.isOwner || photo.uploadedBy.id == myId
    }

    var isUploadingPhotos: Bool { pendingPhotos.contains { !$0.isFailed } }
    var failedPhotoCount: Int { pendingPhotos.filter(\.isFailed).count }

    /// How many more photos may be picked: the event's limit minus those it has and those on their way.
    var photoRoom: Int {
        let has = detail.value?.photos.count ?? 0
        let coming = pendingPhotos.filter { !$0.isFailed }.count
        return max(0, EventDetail.maxPhotos - has - coming)
    }

    /// A newer event from the form or the "who's going" sheet.
    func apply(_ event: EventDetail) {
        generation += 1
        detail = .loaded(event)
        onChanged()
    }

    // MARK: Going

    func setGoing(_ going: Bool) async {
        guard !isChangingGoing, isGoing != going else { return }
        isChangingGoing = true
        defer { isChangingGoing = false }
        do {
            try await repository.setGoing(eventId: eventId, going)
            await loadDetail()
            onChanged()
        } catch {
            show(error)
        }
    }

    // MARK: Deleting

    func delete(deleteExpenses: Bool) async {
        guard !isDeleting, deletion == nil, canDelete else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            deletion = try await repository.deleteEvent(id: eventId, deleteExpenses: deleteExpenses)
        } catch where error.code == .eventNotFound {
            // Gone already (an earlier try went through, or someone else deleted it).
            deletion = EventDeletionResult(movedExpenseCount: 0, deletedExpenseCount: 0, deletedPhotoCount: 0)
        } catch {
            if error.code == .forbidden {
                problem = String(localized: "Only the person who added this event, or the plan's owner, can delete it.")
            } else {
                show(error)
            }
        }
    }

    // MARK: Photos

    /// Picked photos (temporary files, deleted once attached or discarded): uploaded and attached one after
    /// another. Beyond the event's room they are discarded at once.
    func addPhotos(_ files: [URL]) async {
        let room = photoRoom
        for file in files.dropFirst(room) { try? FileManager.default.removeItem(at: file) }
        guard room > 0 else { return }
        pendingPhotos.append(contentsOf: files.prefix(room).map { PendingPhoto(file: $0) })
        await uploadPending()
    }

    func retryFailedPhotos() async {
        guard photosBlocked == nil else { return }
        for index in pendingPhotos.indices where pendingPhotos[index].isFailed {
            pendingPhotos[index].status = .waiting
        }
        await uploadPending()
    }

    func discardFailedPhotos() {
        for photo in pendingPhotos where photo.isFailed {
            try? FileManager.default.removeItem(at: photo.file)
        }
        pendingPhotos.removeAll(where: \.isFailed)
        if pendingPhotos.isEmpty { photosBlocked = nil }
    }

    func deletePhoto(_ photo: EventPhoto) async {
        guard canDelete(photo), deletingPhotoIds.insert(photo.id).inserted else { return }
        defer { deletingPhotoIds.remove(photo.id) }
        do {
            try await repository.deletePhoto(eventId: eventId, photoId: photo.id)
        } catch where error.code == .mediaNotFound {
            // Already deleted.
        } catch {
            if error.code == .forbidden {
                problem = String(localized: "Only the person who added this photo, or the plan's owner, can delete it.")
            } else {
                show(error)
            }
            return
        }
        await loadDetail()
        onChanged()
    }

    // MARK: Private

    private func loadDetail() async {
        generation += 1
        let started = generation
        if detail.value == nil { detail = .loading }
        do {
            let event = try await repository.event(id: eventId)
            guard started == generation else { return }
            detail = .loaded(event)
        } catch {
            guard started == generation else { return }
            if error.code == .eventNotFound {
                if !closesWhenGone, detail.value == nil {
                    detail = .failed(Self.deleted)
                    return
                }
                markGone()
                return
            }
            if [.notPlanMember, .planNotFound].contains(error.code) {
                detail = .failed(ErrorPresentation(
                    title: String(localized: "Event not available"),
                    message: String(localized: "This plan was deleted, or you're no longer a member."),
                    canRetry: false))
                return
            }
            guard detail.value == nil, let presentation = ErrorPresentation(error) else { return }
            detail = .failed(presentation)
        }
    }

    /// Asked again on every load until it is known (offline at first, say).
    private func loadMe() async {
        guard myId == nil else { return }
        myId = try? await currentUser.userId()
    }

    private func markGone() {
        isGone = true
        onChanged()
    }

    private func show(_ error: APIError) {
        switch error.code {
        case .eventNotFound: markGone()
        case .notPlanMember, .planNotFound:
            problem = String(localized: "This plan was deleted, or you're no longer a member.")
        default: problem = ErrorPresentation(error)?.message
        }
    }

    /// What became of one photo.
    private enum AttachOutcome {
        case attached
        /// This photo failed; the others go on. `keepsUpload`: a retry attaches the same upload.
        case failed(String, keepsUpload: Bool, mayBeAttached: Bool)
        /// No photo can be added now (the event is full or gone): the rest are not uploaded.
        case stop(String)
    }

    /// Works through the waiting photos; one run at a time (photos picked meanwhile join it).
    private func uploadPending() async {
        guard !isUploading else { return }
        isUploading = true
        defer { isUploading = false }
        var attached = 0
        while let index = pendingPhotos.firstIndex(where: { $0.status == .waiting }) {
            pendingPhotos[index].status = .uploading
            let photo = pendingPhotos[index]
            switch await attach(photo) {
            case .attached:
                try? FileManager.default.removeItem(at: photo.file)
                pendingPhotos.removeAll { $0.id == photo.id }
                attached += 1
            case .failed(let message, let keepsUpload, let mayBeAttached):
                guard let current = pendingPhotos.firstIndex(where: { $0.id == photo.id }) else { continue }
                if !keepsUpload { pendingPhotos[current].mediaId = nil }
                pendingPhotos[current].mayBeAttached = mayBeAttached
                pendingPhotos[current].status = .failed(message)
            case .stop(let message):
                photosBlocked = message
                for index in pendingPhotos.indices where !pendingPhotos[index].isFailed {
                    pendingPhotos[index].status = .failed(message)
                }
            }
        }
        if attached > 0 && !isGone {
            await loadDetail()
            onChanged()
        }
    }

    private func attach(_ photo: PendingPhoto) async -> AttachOutcome {
        let mediaId: String
        if let uploaded = photo.mediaId {
            mediaId = uploaded
        } else {
            do {
                mediaId = try await uploader.upload(fileAt: photo.file, as: .eventPhoto).mediaId
            } catch {
                return .failed(PhotoUploadProblem.message(for: error), keepsUpload: false, mayBeAttached: false)
            }
            if let index = pendingPhotos.firstIndex(where: { $0.id == photo.id }) {
                pendingPhotos[index].mediaId = mediaId
            }
        }
        do {
            _ = try await repository.addPhoto(eventId: eventId, mediaId: mediaId)
            return .attached
        } catch {
            switch error.code {
            case .mediaNotFound where photo.mayBeAttached:
                // The earlier attach whose answer was lost went through: the upload is used.
                return .attached
            case .mediaNotFound, .mediaNotReady:
                // The upload expired or can't be used: a retry uploads the photo again.
                return .failed(String(localized: "The photo couldn't be used. Try again."),
                               keepsUpload: false, mayBeAttached: false)
            case .validationFailed:
                return .stop(error.serverError?.fieldErrors.first?.message
                    ?? String(localized: "This event can't take more photos."))
            case .eventNotFound:
                markGone()
                return .stop(String(localized: "This event was deleted meanwhile."))
            case .notPlanMember, .planNotFound:
                return .stop(String(localized: "This plan was deleted, or you're no longer a member."))
            default:
                // Maybe it went through and only the answer was lost: the retry sends the same upload.
                return .failed(ErrorPresentation(error)?.message ?? String(localized: "The photo wasn't added. Try again."),
                               keepsUpload: true,
                               mayBeAttached: photo.mayBeAttached || error.isRetryable || error.code == nil)
            }
        }
    }

    static let deleted = ErrorPresentation(
        title: String(localized: "Deleted"),
        message: String(localized: "This event was deleted."),
        canRetry: false)
}
