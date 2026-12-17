import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct DeletePlanViewModelTests {
    private final class Deleted {
        var results: [Date?] = []
    }

    private func makeViewModel(
        settings: MockPlanSettingsRepository = MockPlanSettingsRepository(), deleted: Deleted = Deleted()
    ) -> DeletePlanViewModel {
        DeletePlanViewModel(
            plan: PlanFixtures.lisbonDetail, settings: settings, onDeleted: { deleted.results.append($0) })
    }

    @Test func showsWhatTheDeletionTakesWithIt() async {
        let viewModel = makeViewModel()

        await viewModel.loadPreview()

        #expect(viewModel.preview.value == PlanFixtures.deletionPreview)
    }

    @Test func aFailedPreviewCanBeRetried() async {
        let calls = CallCounter()
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onPreview: { () throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw .transport(.timedOut) }
            return PlanFixtures.deletionPreview
        }))

        await viewModel.loadPreview()
        guard case .failed(let error) = viewModel.preview else { Issue.record("expected a failure"); return }
        #expect(error.canRetry)

        await viewModel.loadPreview()
        #expect(viewModel.preview.value != nil)
    }

    @Test func theTitleMustMatchExactlyIgnoringSurroundingSpaces() async {
        let viewModel = makeViewModel()
        await viewModel.loadPreview()

        viewModel.confirmText = "lisbon long weekend"
        #expect(!viewModel.canDelete)
        viewModel.confirmText = "Lisbon long"
        #expect(!viewModel.canDelete)
        viewModel.confirmText = "  Lisbon long weekend "
        #expect(viewModel.canDelete)
    }

    @Test func nothingIsDeletedBeforeThePreviewIsShown() async {
        let settings = MockPlanSettingsRepository()
        let viewModel = makeViewModel(settings: settings)

        viewModel.confirmText = PlanFixtures.lisbonDetail.title
        await viewModel.delete()

        #expect(settings.calls.confirmTitles.isEmpty)
    }

    @Test func deletesWithTheTrimmedTitle() async {
        let settings = MockPlanSettingsRepository()
        let deleted = Deleted()
        let viewModel = makeViewModel(settings: settings, deleted: deleted)
        await viewModel.loadPreview()

        viewModel.confirmText = " Lisbon long weekend "
        await viewModel.delete()

        #expect(settings.calls.confirmTitles == ["Lisbon long weekend"])
        #expect(deleted.results == [MockPlanSettingsRepository.deletion.purgeAfter])
    }

    @Test func aMismatchSaysSoAndTypingClearsIt() async {
        let deleted = Deleted()
        let viewModel = makeViewModel(
            settings: MockPlanSettingsRepository(onDelete: { _ throws(APIError) in
                throw ServerErrors.make(.confirmationMismatch, status: 422)
            }),
            deleted: deleted)
        await viewModel.loadPreview()

        viewModel.confirmText = PlanFixtures.lisbonDetail.title
        await viewModel.delete()
        #expect(viewModel.deleteProblem != nil)
        #expect(deleted.results.isEmpty)

        viewModel.confirmText += " "
        #expect(viewModel.deleteProblem == nil)
    }

    @Test func aDeleteWhoseAnswerWasLostCountsAsDone() async {
        let deleted = Deleted()
        let viewModel = makeViewModel(
            settings: MockPlanSettingsRepository(onDelete: { _ throws(APIError) in
                throw ServerErrors.make(.planNotFound, status: 404)
            }),
            deleted: deleted)
        await viewModel.loadPreview()

        viewModel.confirmText = PlanFixtures.lisbonDetail.title
        await viewModel.delete()

        #expect(deleted.results == [nil])
        #expect(viewModel.deleteProblem == nil)
    }

    @Test func aMemberIsToldOnlyTheOwnerDeletes() async {
        let deleted = Deleted()
        let viewModel = makeViewModel(
            settings: MockPlanSettingsRepository(onDelete: { _ throws(APIError) in
                throw ServerErrors.make(.forbidden, status: 403)
            }),
            deleted: deleted)
        await viewModel.loadPreview()

        viewModel.confirmText = PlanFixtures.lisbonDetail.title
        await viewModel.delete()

        #expect(viewModel.deleteProblem != nil)
        #expect(deleted.results.isEmpty)
    }

    @Test func matchesAsTheServerDoesScalarByScalarKeepingNoBreakSpaces() async {
        let cafe = PlanSettingsFixtures.plan(title: "Caf\u{E9}")
        let viewModel = DeletePlanViewModel(plan: cafe, settings: MockPlanSettingsRepository(), onDeleted: { _ in })
        await viewModel.loadPreview()

        viewModel.confirmText = "Cafe\u{301}"   // looks the same, composed differently
        #expect(!viewModel.titleMatches)
        viewModel.confirmText = "\u{A0}Caf\u{E9}"   // the server keeps a no-break space
        #expect(!viewModel.titleMatches)
        viewModel.confirmText = "\tCaf\u{E9}\n"
        #expect(viewModel.titleMatches)
    }

    @Test func aSecondDeleteWhileTheFirstRunsIsIgnored() async {
        let gate = Gate()
        let settings = MockPlanSettingsRepository(onDelete: { _ throws(APIError) in
            await gate.pass()
            return MockPlanSettingsRepository.deletion
        })
        let viewModel = makeViewModel(settings: settings)
        await viewModel.loadPreview()
        viewModel.confirmText = PlanFixtures.lisbonDetail.title

        let first = Task { await viewModel.delete() }
        await gate.waitUntilReached()
        await viewModel.delete()
        gate.open()
        await first.value

        #expect(settings.calls.confirmTitles.count == 1)
    }
}
