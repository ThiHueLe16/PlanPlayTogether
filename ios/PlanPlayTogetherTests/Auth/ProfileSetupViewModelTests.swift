import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct ProfileSetupViewModelTests {
    private let completions = CallCounter()

    private func makeViewModel(
        _ repository: MockProfileSetupRepository, uploader: MockMediaUploader = MockMediaUploader()
    ) -> ProfileSetupViewModel {
        let completions = completions
        return ProfileSetupViewModel(
            repository: repository, uploader: uploader, handleCheckDelay: .zero,
            onComplete: { completions.increment() }, onSignOut: {})
    }

    private func filledIn(_ viewModel: ProfileSetupViewModel) {
        viewModel.displayName = " Anna "
        viewModel.handle = "Anna_S"
    }

    // MARK: Loading

    @Test func loadsAndPrefillsWhatIsAlreadySet() async {
        let repository = MockProfileSetupRepository(onLoad: { () throws(APIError) in
            UserProfile(id: "u-1", displayName: "Anna", profileComplete: false)
        })
        let viewModel = makeViewModel(repository)

        await viewModel.load()

        #expect(viewModel.profile.value?.id == "u-1")
        #expect(viewModel.displayName == "Anna")
        #expect(viewModel.handle.isEmpty)
        #expect(completions.value == 0)
    }

    @Test func anAlreadyCompleteProfileSkipsTheScreen() async {
        let viewModel = makeViewModel(MockProfileSetupRepository(onLoad: { () throws(APIError) in
            MockProfileSetupRepository.complete
        }))

        await viewModel.load()

        #expect(completions.value == 1)
    }

    @Test func aFailedLoadCanBeRetried() async {
        let failures = CallCounter()
        let repository = MockProfileSetupRepository(onLoad: { () throws(APIError) in
            failures.increment()
            if failures.value == 1 { throw .transport(.notConnectedToInternet) }
            return MockProfileSetupRepository.incomplete
        })
        let viewModel = makeViewModel(repository)

        await viewModel.load()
        guard case .failed(let error) = viewModel.profile else { Issue.record("expected a failure"); return }
        #expect(error.canRetry)

        await viewModel.load()
        #expect(viewModel.profile.value == MockProfileSetupRepository.incomplete)
    }

    // MARK: Handle check

    @Test func anInvalidHandleIsNotChecked() async {
        let repository = MockProfileSetupRepository()
        let viewModel = makeViewModel(repository)

        viewModel.handle = "a!"
        await viewModel.checkHandle()

        #expect(viewModel.handleStatus == .invalid)
        #expect(repository.calls.checked.isEmpty)
        #expect(!viewModel.canSave)
    }

    @Test func checksTheNormalizedHandle() async {
        let repository = MockProfileSetupRepository(onCheck: { handle throws(APIError) in
            HandleAvailability(handle: handle, available: handle != "taken")
        })
        let viewModel = makeViewModel(repository)

        viewModel.handle = " Anna_S"
        await viewModel.checkHandle()
        #expect(viewModel.handleStatus == .available)
        #expect(repository.calls.checked == ["anna_s"])

        viewModel.handle = "taken"
        await viewModel.checkHandle()
        #expect(viewModel.handleStatus == .taken)
    }

    @Test func anAnswerForAnOlderHandleIsDropped() async {
        let gate = Gate()
        let repository = MockProfileSetupRepository(onCheck: { handle throws(APIError) in
            await gate.pass()
            return HandleAvailability(handle: handle, available: false)
        })
        let viewModel = makeViewModel(repository)

        viewModel.handle = "anna"
        let check = Task { await viewModel.checkHandle() }
        await gate.waitUntilReached()
        viewModel.handle = "anna_s"
        gate.open()
        await check.value

        #expect(viewModel.handleStatus == .checking)
    }

    @Test func aFailedCheckStillAllowsSaving() async {
        let viewModel = makeViewModel(MockProfileSetupRepository(onCheck: { _ throws(APIError) in
            throw .transport(.timedOut)
        }))
        filledIn(viewModel)

        await viewModel.checkHandle()

        #expect(viewModel.handleStatus == .unknown)
        #expect(viewModel.canSave)
    }

    // MARK: Saving

    @Test func savesTrimmedNamesAndCompletes() async {
        let repository = MockProfileSetupRepository()
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(repository, uploader: uploader)
        filledIn(viewModel)

        await viewModel.save()

        #expect(repository.calls.names.map(\.handle) == ["anna_s"])
        #expect(repository.calls.names.map(\.displayName) == ["Anna"])
        #expect(uploader.kinds.isEmpty)
        #expect(completions.value == 1)
    }

    @Test func aTakenHandleStaysOnTheScreen() async {
        let viewModel = makeViewModel(MockProfileSetupRepository(onNames: { _, _ throws(APIError) in
            throw ServerErrors.make(.handleTaken, status: 409)
        }))
        filledIn(viewModel)

        await viewModel.save()

        #expect(viewModel.handleStatus == .taken)
        #expect(viewModel.handleProblem != nil)
        #expect(!viewModel.canSave)
        #expect(!viewModel.namesSaved)
        #expect(completions.value == 0)

        viewModel.handle = "anna_s2"
        #expect(viewModel.handleProblem == nil)
    }

    @Test func refusedCharactersAreShownOnTheirField() async {
        let viewModel = makeViewModel(MockProfileSetupRepository(onNames: { _, _ throws(APIError) in
            throw ServerErrors.invalidField("displayName")
        }))
        filledIn(viewModel)

        await viewModel.save()

        #expect(viewModel.displayNameProblem != nil)
        #expect(viewModel.phase == .editing)
    }

    @Test func uploadsAndAttachesThePhotoAfterTheNames() async {
        let repository = MockProfileSetupRepository()
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(repository, uploader: uploader)
        filledIn(viewModel)
        viewModel.setAvatar(TestImages.jpeg(width: 10, height: 10))

        await viewModel.save()

        #expect(uploader.kinds == [.avatar])
        #expect(repository.calls.avatars == ["m1"])
        #expect(completions.value == 1)
    }

    @Test func aFailedUploadKeepsTheNamesAndOffersRetryOrSkip() async {
        let repository = MockProfileSetupRepository()
        let uploader = MockMediaUploader { number throws(MediaUploadError) in
            if number == 1 { throw .transport(.networkConnectionLost) }
            return MockMediaUploader.media("m\(number)")
        }
        let viewModel = makeViewModel(repository, uploader: uploader)
        filledIn(viewModel)
        viewModel.setAvatar(Data([1, 2, 3]))

        await viewModel.save()
        guard case .avatarFailed = viewModel.phase else { Issue.record("expected the photo to fail"); return }
        #expect(viewModel.namesSaved)
        #expect(completions.value == 0)

        await viewModel.save()
        #expect(repository.calls.names.count == 1)
        #expect(repository.calls.avatars == ["m2"])
        #expect(completions.value == 1)
    }

    @Test func aRetryAttachesTheSameUploadInsteadOfUploadingAgain() async {
        let attempts = CallCounter()
        let repository = MockProfileSetupRepository(onAvatar: { _ throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw .transport(.timedOut) }
            return MockProfileSetupRepository.complete
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(repository, uploader: uploader)
        filledIn(viewModel)
        viewModel.setAvatar(Data([1]))

        await viewModel.save()
        await viewModel.save()

        #expect(uploader.kinds.count == 1)
        #expect(repository.calls.avatars == ["m1", "m1"])
        #expect(completions.value == 1)
    }

    @Test func anUnusableUploadIsReplacedOnTheNextTry() async {
        let attempts = CallCounter()
        let repository = MockProfileSetupRepository(onAvatar: { _ throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw ServerErrors.make(.mediaNotFound, status: 404) }
            return MockProfileSetupRepository.complete
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(repository, uploader: uploader)
        filledIn(viewModel)
        viewModel.setAvatar(Data([1]))

        await viewModel.save()
        await viewModel.save()

        #expect(repository.calls.avatars == ["m1", "m2"])
    }

    @Test func savingWaitsUntilAPickedPhotoIsLoaded() async {
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(MockProfileSetupRepository(), uploader: uploader)
        filledIn(viewModel)

        viewModel.beginPhotoLoad()
        #expect(!viewModel.canSave)
        await viewModel.save()
        #expect(completions.value == 0)

        #expect(viewModel.setAvatar(Data([1])))
        await viewModel.save()
        #expect(uploader.kinds == [.avatar])
        #expect(completions.value == 1)
    }

    @Test func aPhotoThatCantBeLoadedSaysSo() {
        let viewModel = makeViewModel(MockProfileSetupRepository())
        filledIn(viewModel)

        viewModel.beginPhotoLoad()
        viewModel.photoFailedToLoad()

        #expect(viewModel.photoProblem != nil)
        #expect(viewModel.avatarData == nil)
        #expect(viewModel.canSave)
    }

    @Test func aLateAvailabilityAnswerCantUndoHandleTaken() async {
        let gate = Gate()
        let repository = MockProfileSetupRepository(
            onCheck: { handle throws(APIError) in
                await gate.pass()
                return HandleAvailability(handle: handle, available: true)
            },
            onNames: { _, _ throws(APIError) in throw ServerErrors.make(.handleTaken, status: 409) })
        let viewModel = makeViewModel(repository)
        filledIn(viewModel)

        let check = Task { await viewModel.checkHandle() }
        await gate.waitUntilReached()
        await viewModel.save()
        gate.open()
        await check.value

        #expect(viewModel.handleStatus == .taken)
        #expect(!viewModel.canSave)
        viewModel.handle = "ANNA_S" // the same handle typed differently is still taken
        await viewModel.checkHandle()
        #expect(viewModel.handleStatus == .taken)
    }

    @Test func skippingThePhotoCompletesOnlyOnceTheNamesAreSaved() async {
        let viewModel = makeViewModel(MockProfileSetupRepository(), uploader: MockMediaUploader { _ throws(MediaUploadError) in
            throw .tooLarge
        })
        await viewModel.skipAvatar()
        #expect(completions.value == 0)

        filledIn(viewModel)
        viewModel.setAvatar(Data([1]))
        await viewModel.save()
        await viewModel.skipAvatar()

        #expect(completions.value == 1)
    }
}
