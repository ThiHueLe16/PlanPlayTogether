import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct EventDetailViewModelTests {
    /// Picked-photo files; the mock uploader never reads them.
    private func files(_ count: Int) -> [URL] {
        (0..<count).map { _ in FileManager.default.temporaryDirectory.appendingPathComponent("test-\(UUID().uuidString).jpg") }
    }

    private final class Changes {
        var count = 0
    }

    private func makeViewModel(
        repository: MockItineraryRepository = MockItineraryRepository(),
        me: String? = ItineraryFixtures.anna.id,
        role: PlanRole = .owner,
        uploader: MockMediaUploader = MockMediaUploader(),
        changes: Changes = Changes()
    ) -> EventDetailViewModel {
        EventDetailViewModel(
            eventId: ItineraryFixtures.dinner.id, context: ItineraryTestData.context(myRole: role),
            repository: repository, currentUser: MockCurrentUser(id: me), uploader: uploader,
            onChanged: { changes.count += 1 })
    }

    @Test func loadsTheEventAndWhoIAm() async {
        let viewModel = makeViewModel()

        await viewModel.load()

        #expect(viewModel.detail.value == ItineraryFixtures.dinnerDetail)
        #expect(viewModel.myId == "u-anna")
        #expect(viewModel.isGoing == true)
    }

    @Test func withoutKnowingWhoIAmThereIsNoGoingToggle() async {
        let viewModel = makeViewModel(me: nil)

        await viewModel.load()

        #expect(viewModel.isGoing == nil)
    }

    @Test func goingOrNotIsSentAndTheEventReloads() async {
        let tram = ItineraryFixtures.tramDetail   // Anna and Ben listed
        let repository = MockItineraryRepository(onEvent: { _ throws(APIError) in tram })
        let changes = Changes()
        let viewModel = makeViewModel(repository: repository, me: "u-maya", changes: changes)
        await viewModel.load()
        #expect(viewModel.isGoing == false)

        await viewModel.setGoing(true)
        await viewModel.setGoing(false)   // still "not going" in the reloaded fixture: sent again

        #expect(repository.calls.going == [true])
        #expect(repository.calls.eventLoads == 2)
        #expect(changes.count == 1)
    }

    @Test func theCreatorOrTheOwnerMayDelete() async {
        let byBen = MockItineraryRepository(onEvent: { _ throws(APIError) in ItineraryTestData.dinner(createdBy: ItineraryFixtures.ben) })

        let owner = makeViewModel(repository: byBen, me: "u-anna", role: .owner)
        let creator = makeViewModel(repository: byBen, me: "u-ben", role: .member)
        let other = makeViewModel(repository: byBen, me: "u-maya", role: .member)
        await owner.load()
        await creator.load()
        await other.load()

        #expect(owner.canDelete)
        #expect(creator.canDelete)
        #expect(!other.canDelete)
        let bensPhoto = ItineraryFixtures.dinnerDetail.photos[0]
        #expect(other.canDelete(bensPhoto) == false)
        #expect(creator.canDelete(bensPhoto))
    }

    @Test func deletingRecordsWhatHappened() async {
        let repository = MockItineraryRepository()
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()

        await viewModel.delete(deleteExpenses: true)

        #expect(repository.calls.deletes == [true])
        #expect(viewModel.deletion == MockItineraryRepository.deletion)
        await viewModel.delete(deleteExpenses: false)
        #expect(repository.calls.deletes == [true])
    }

    @Test func anEventAlreadyGoneCountsAsDeleted() async {
        let viewModel = makeViewModel(repository: MockItineraryRepository(onDelete: { _ throws(APIError) in
            throw ServerErrors.make(.eventNotFound, status: 404)
        }))
        await viewModel.load()

        await viewModel.delete(deleteExpenses: false)

        #expect(viewModel.deletion != nil)
        #expect(viewModel.problem == nil)
    }

    @Test func aRefusedDeleteIsExplained() async {
        let viewModel = makeViewModel(repository: MockItineraryRepository(onDelete: { _ throws(APIError) in
            throw ServerErrors.make(.forbidden, status: 403)
        }))
        await viewModel.load()

        await viewModel.delete(deleteExpenses: false)

        #expect(viewModel.deletion == nil)
        #expect(viewModel.problem != nil)
    }

    @Test func photosAreUploadedAttachedAndTheEventReloads() async {
        let repository = MockItineraryRepository()
        let uploader = MockMediaUploader()
        let changes = Changes()
        let viewModel = makeViewModel(repository: repository, uploader: uploader, changes: changes)
        await viewModel.load()

        await viewModel.addPhotos(files(2))

        #expect(uploader.kinds == [.eventPhoto, .eventPhoto])
        #expect(repository.calls.addedMediaIds == ["m1", "m2"])
        #expect(viewModel.pendingPhotos.isEmpty)
        #expect(repository.calls.eventLoads == 2)
        #expect(changes.count == 1)
    }

    @Test func aPhotoThatFailedToAttachIsRetriedWithItsUpload() async {
        let calls = CallCounter()
        let repository = MockItineraryRepository(onAddPhoto: { _ throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw .transport(.timedOut) }
            return ItineraryFixtures.dinnerDetail.photos[0]
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(repository: repository, uploader: uploader)
        await viewModel.load()

        await viewModel.addPhotos(files(1))
        #expect(viewModel.failedPhotoCount == 1)
        await viewModel.retryFailedPhotos()

        #expect(uploader.kinds == [.eventPhoto])
        #expect(repository.calls.addedMediaIds == ["m1", "m1"])
        #expect(viewModel.pendingPhotos.isEmpty)
    }

    @Test func anUnusableUploadIsUploadedAgain() async {
        let calls = CallCounter()
        let repository = MockItineraryRepository(onAddPhoto: { _ throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw ServerErrors.make(.mediaNotReady, status: 422) }
            return ItineraryFixtures.dinnerDetail.photos[0]
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(repository: repository, uploader: uploader)
        await viewModel.load()

        await viewModel.addPhotos(files(1))
        await viewModel.retryFailedPhotos()

        #expect(repository.calls.addedMediaIds == ["m1", "m2"])
    }

    @Test func aFailedUploadCanBeDiscarded() async {
        let viewModel = makeViewModel(uploader: MockMediaUploader { _ throws(MediaUploadError) in throw .tooLarge })
        await viewModel.load()

        await viewModel.addPhotos(files(1))
        #expect(viewModel.failedPhotoCount == 1)
        viewModel.discardFailedPhotos()

        #expect(viewModel.pendingPhotos.isEmpty)
    }

    @Test func photosPickedDuringAnUploadJoinIt() async {
        let gate = Gate()
        let calls = CallCounter()
        let repository = MockItineraryRepository(onAddPhoto: { _ throws(APIError) in
            calls.increment()
            if calls.value == 1 { await gate.pass() }
            return ItineraryFixtures.dinnerDetail.photos[0]
        })
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()

        let first = Task { await viewModel.addPhotos(files(1)) }
        await gate.waitUntilReached()
        await viewModel.addPhotos(files(1))   // returns at once: the running upload takes it
        #expect(viewModel.isUploadingPhotos)
        gate.open()
        await first.value

        #expect(repository.calls.addedMediaIds == ["m1", "m2"])
        #expect(viewModel.pendingPhotos.isEmpty)
    }

    @Test func deletingAPhotoReloadsTheEvent() async {
        let repository = MockItineraryRepository()
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()

        await viewModel.deletePhoto(ItineraryFixtures.dinnerDetail.photos[1])

        #expect(repository.calls.deletedPhotoIds == ["ph-2"])
        #expect(repository.calls.eventLoads == 2)
    }

    @Test func someoneElsesPhotoIsntDeletedByAMember() async {
        let repository = MockItineraryRepository()
        let viewModel = makeViewModel(repository: repository, me: "u-maya", role: .member)
        await viewModel.load()

        await viewModel.deletePhoto(ItineraryFixtures.dinnerDetail.photos[0])

        #expect(repository.calls.deletedPhotoIds.isEmpty)
    }

    @Test func openedFromAnOldLinkADeletedEventSaysSo() async {
        let viewModel = EventDetailViewModel(
            eventId: "ev-gone", context: ItineraryTestData.context(myRole: .owner),
            repository: MockItineraryRepository(onEvent: { _ throws(APIError) in
                throw ServerErrors.make(.eventNotFound, status: 404)
            }),
            currentUser: MockCurrentUser(id: ItineraryFixtures.anna.id), uploader: MockMediaUploader(),
            closesWhenGone: false)

        await viewModel.load()

        #expect(!viewModel.isGone)
        guard case .failed(let problem) = viewModel.detail else {
            Issue.record("Expected the deleted state")
            return
        }
        #expect(problem.message == "This event was deleted.")
    }

    @Test func anEventDeletedElsewhereClosesTheScreen() async {
        let viewModel = makeViewModel(repository: MockItineraryRepository(onEvent: { _ throws(APIError) in
            throw ServerErrors.make(.eventNotFound, status: 404)
        }))

        await viewModel.load()

        #expect(viewModel.isGone)
    }

    @Test func goingOnAnEventDeletedElsewhereClosesTheScreen() async {
        let viewModel = makeViewModel(
            repository: MockItineraryRepository(
                onEvent: { _ throws(APIError) in ItineraryFixtures.tramDetail },
                onGoing: { _ throws(APIError) in throw ServerErrors.make(.eventNotFound, status: 404) }),
            me: "u-maya")
        await viewModel.load()

        await viewModel.setGoing(true)

        #expect(viewModel.isGone)
        #expect(viewModel.problem == nil)
    }

    @Test func aRetryAfterALostAttachAnswerDoesntAddThePhotoTwice() async {
        let calls = CallCounter()
        let repository = MockItineraryRepository(onAddPhoto: { _ throws(APIError) in
            calls.increment()
            // The first attach went through but its answer was lost; the upload is now used.
            if calls.value == 1 { throw .transport(.timedOut) }
            throw ServerErrors.make(.mediaNotFound, status: 404)
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(repository: repository, uploader: uploader)
        await viewModel.load()

        await viewModel.addPhotos(files(1))
        await viewModel.retryFailedPhotos()

        #expect(uploader.kinds == [.eventPhoto])
        #expect(repository.calls.addedMediaIds == ["m1", "m1"])
        #expect(viewModel.pendingPhotos.isEmpty)
    }

    @Test func aFullEventStopsTheRestWithoutUploadingThem() async {
        let repository = MockItineraryRepository(onAddPhoto: { _ throws(APIError) in
            throw ServerErrors.invalidField("mediaId")
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(repository: repository, uploader: uploader)
        await viewModel.load()

        await viewModel.addPhotos(files(3))

        #expect(uploader.kinds.count == 1)
        #expect(viewModel.failedPhotoCount == 3)
        #expect(viewModel.photosBlocked != nil)
        await viewModel.retryFailedPhotos()
        #expect(uploader.kinds.count == 1)
        viewModel.discardFailedPhotos()
        #expect(viewModel.photosBlocked == nil)
    }

    @Test func anEventDeletedDuringUploadsStopsThemAndCloses() async {
        let repository = MockItineraryRepository(onAddPhoto: { _ throws(APIError) in
            throw ServerErrors.make(.eventNotFound, status: 404)
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(repository: repository, uploader: uploader)
        await viewModel.load()

        await viewModel.addPhotos(files(2))

        #expect(uploader.kinds.count == 1)
        #expect(viewModel.isGone)
    }

    @Test func onlyAsManyPhotosAsTheEventHasRoomFor() async {
        let photo = ItineraryFixtures.dinnerDetail.photos[0]
        let nearlyFull = ItineraryTestData.dinner(photos: Array(repeating: photo, count: EventDetail.maxPhotos - 1))
        let repository = MockItineraryRepository(onEvent: { _ throws(APIError) in nearlyFull })
        let viewModel = makeViewModel(repository: repository)
        await viewModel.load()
        #expect(viewModel.photoRoom == 1)

        await viewModel.addPhotos(files(3))

        #expect(repository.calls.addedMediaIds.count == 1)
    }
}
