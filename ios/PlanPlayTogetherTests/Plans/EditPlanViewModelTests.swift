import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct EditPlanViewModelTests {
    private final class Saved {
        var plans: [PlanDetail] = []
        var rebased: [PlanDetail] = []
    }

    private func makeViewModel(
        plan: PlanDetail = PlanFixtures.lisbonDetail,
        settings: MockPlanSettingsRepository = MockPlanSettingsRepository(),
        plans: MockPlansRepository = MockPlansRepository(),
        uploader: MockMediaUploader = MockMediaUploader(),
        saved: Saved = Saved()
    ) -> EditPlanViewModel {
        EditPlanViewModel(
            plan: plan, settings: settings, plans: plans, uploader: uploader,
            onSaved: { saved.plans.append($0) }, onRebased: { saved.rebased.append($0) })
    }

    @Test func startsWithThePlansValuesAndNoChanges() {
        let viewModel = makeViewModel()

        #expect(viewModel.draft == PlanDraft(plan: PlanFixtures.lisbonDetail))
        #expect(!viewModel.hasChanges)
    }

    @Test func savingWithoutChangesSendsNothing() async {
        let settings = MockPlanSettingsRepository()
        let saved = Saved()
        let viewModel = makeViewModel(settings: settings, saved: saved)

        await viewModel.save()

        #expect(settings.calls.updates.isEmpty)
        #expect(saved.plans == [PlanFixtures.lisbonDetail])
    }

    @Test func sendsOnlyTheChangeWithTheVersionAndHandsBackTheUpdatedPlan() async {
        let updated = PlanSettingsFixtures.plan(title: "Lisbon & Sintra", version: 4)
        let settings = MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in updated })
        let saved = Saved()
        let viewModel = makeViewModel(settings: settings, saved: saved)

        viewModel.draft.title = "Lisbon & Sintra"
        #expect(viewModel.hasChanges)
        await viewModel.save()

        var expected = UpdatePlanBody(version: 3)
        expected.title = .set("Lisbon & Sintra")
        #expect(settings.calls.updates == [expected])
        #expect(saved.plans == [updated])
    }

    @Test func anInvalidDraftIsNotSent() async {
        let settings = MockPlanSettingsRepository()
        let viewModel = makeViewModel(settings: settings)

        viewModel.draft.title = "  "
        await viewModel.save()

        #expect(settings.calls.updates.isEmpty)
        #expect(viewModel.problem(for: .title) != nil)
    }

    @Test func removingTheCoverClearsIt() async {
        let settings = MockPlanSettingsRepository()
        let viewModel = makeViewModel(
            plan: PlanSettingsFixtures.plan(coverUrl: URL(string: "https://example.com/c")), settings: settings)
        #expect(viewModel.showsCurrentCover)

        viewModel.removeCover()
        #expect(viewModel.cover == .remove)
        #expect(!viewModel.showsCurrentCover)
        await viewModel.save()

        #expect(settings.calls.updates.first?.coverMediaId == .clear)
    }

    @Test func droppingAPickedPhotoOnAPlanWithoutCoverIsNoChange() {
        let viewModel = makeViewModel()

        viewModel.replaceCover(with: Data([1]))
        #expect(viewModel.hasChanges)
        viewModel.removeCover()

        #expect(viewModel.cover == .keep)
        #expect(!viewModel.hasChanges)
    }

    @Test func aNewCoverIsUploadedOnceAndReusedOnRetry() async {
        let calls = CallCounter()
        let settings = MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw .transport(.timedOut) }
            return PlanFixtures.lisbonDetail
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(settings: settings, uploader: uploader)

        viewModel.replaceCover(with: Data([1, 2]))
        await viewModel.save()
        #expect(viewModel.saveProblem != nil)
        await viewModel.save()

        #expect(uploader.kinds == [.planCover])
        #expect(settings.calls.updates.map(\.coverMediaId) == [.set("m1"), .set("m1")])
    }

    @Test func anUnusableUploadIsUploadedAgainNextTime() async {
        let calls = CallCounter()
        let settings = MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw ServerErrors.make(.mediaNotReady, status: 422) }
            return PlanFixtures.lisbonDetail
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(settings: settings, uploader: uploader)

        viewModel.replaceCover(with: Data([1]))
        await viewModel.save()
        #expect(viewModel.problem(for: .coverMediaId) != nil)
        await viewModel.save()

        #expect(settings.calls.updates.map(\.coverMediaId) == [.set("m1"), .set("m2")])
    }

    @Test func aConflictTakesTheirVersionAndKeepsMyEdits() async {
        let theirs = PlanSettingsFixtures.plan(destination: "Porto", description: "Their notes", version: 4)
        let calls = CallCounter()
        let settings = MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw ServerErrors.make(.versionConflict, status: 409) }
            return theirs
        })
        let saved = Saved()
        let viewModel = makeViewModel(
            settings: settings, plans: MockPlansRepository(onPlan: { _ throws(APIError) in theirs }), saved: saved)

        viewModel.draft.title = "Mine"
        await viewModel.save()

        #expect(saved.plans.isEmpty)
        #expect(saved.rebased == [theirs])
        #expect(viewModel.conflictNotice != nil)
        #expect(viewModel.plan == theirs)
        #expect(viewModel.draft.title == "Mine")
        #expect(viewModel.draft.destination == "Porto")
        #expect(viewModel.draft.description == "Their notes")

        await viewModel.save()
        var expected = UpdatePlanBody(version: 4)
        expected.title = .set("Mine")
        #expect(settings.calls.updates.last == expected)
        #expect(saved.plans == [theirs])
    }

    @Test func aConflictDoesntUndoTheirRenameForMySpaces() async {
        let theirs = PlanSettingsFixtures.plan(title: "Porto weekend", version: 4)
        let viewModel = makeViewModel(
            settings: MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
                throw ServerErrors.make(.versionConflict, status: 409)
            }),
            plans: MockPlansRepository(onPlan: { _ throws(APIError) in theirs }))

        viewModel.draft.title += " "
        viewModel.draft.destination = "Sintra"
        await viewModel.save()

        #expect(viewModel.draft.title == "Porto weekend")
        #expect(viewModel.draft.destination == "Sintra")
    }

    @Test func aConflictKeepsTheUploadedCover() async {
        let theirs = PlanSettingsFixtures.plan(version: 4)
        let calls = CallCounter()
        let settings = MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw ServerErrors.make(.versionConflict, status: 409) }
            return theirs
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(
            settings: settings, plans: MockPlansRepository(onPlan: { _ throws(APIError) in theirs }),
            uploader: uploader)

        viewModel.replaceCover(with: Data([1]))
        await viewModel.save()
        await viewModel.save()

        #expect(uploader.kinds == [.planCover])
        #expect(settings.calls.updates.map(\.coverMediaId) == [.set("m1"), .set("m1")])
        #expect(settings.calls.updates.last?.version == 4)
    }

    @Test func aRemovalTheyAlreadyMadeIsNoLongerAChange() async {
        let theirs = PlanSettingsFixtures.plan(coverUrl: nil, version: 4)
        let viewModel = makeViewModel(
            plan: PlanSettingsFixtures.plan(coverUrl: URL(string: "https://example.com/c")),
            settings: MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
                throw ServerErrors.make(.versionConflict, status: 409)
            }),
            plans: MockPlansRepository(onPlan: { _ throws(APIError) in theirs }))

        viewModel.removeCover()
        await viewModel.save()

        #expect(viewModel.cover == .keep)
        #expect(!viewModel.hasChanges)
    }

    @Test func aPhotoPickedWhileSavingIsIgnored() async {
        let gate = Gate()
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
            await gate.pass()
            return PlanFixtures.lisbonDetail
        }))

        viewModel.draft.title = "Mine"
        let save = Task { await viewModel.save() }
        await gate.waitUntilReached()
        viewModel.beginCoverLoad()
        #expect(!viewModel.replaceCover(with: Data([1])))
        gate.open()
        await save.value

        #expect(viewModel.cover == .keep)
        #expect(!viewModel.isLoadingCover)
    }

    @Test func aPickedPhotoCountsAsACoverEvenWithoutAPreview() {
        let viewModel = makeViewModel()
        #expect(!viewModel.hasCover)

        viewModel.replaceCover(with: Data([1]))

        #expect(viewModel.hasCover)
    }

    @Test func aConflictThatCantReloadSaysSo() async {
        let viewModel = makeViewModel(
            settings: MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
                throw ServerErrors.make(.versionConflict, status: 409)
            }),
            plans: MockPlansRepository(onPlan: { _ throws(APIError) in throw .transport(.timedOut) }))

        viewModel.draft.title = "Mine"
        await viewModel.save()

        #expect(viewModel.saveProblem != nil)
        #expect(viewModel.plan == PlanFixtures.lisbonDetail)
        #expect(viewModel.draft.title == "Mine")
    }

    @Test func eventsOutsideTheNewDatesBlameTheDatesUntilTheyChange() async {
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
            throw ServerErrors.make(.eventOutsidePlanDates, status: 422, details: .object([
                "eventIds": .array([.string("e-1"), .string("e-2")]),
            ]))
        }))

        viewModel.draft.endDate = CalendarDate("2026-12-12")!
        await viewModel.save()
        #expect(viewModel.problem(for: .endDate) != nil)

        viewModel.setStartDate(CalendarDate("2026-12-11")!)
        #expect(viewModel.problem(for: .endDate) == nil)
    }

    @Test func aLockedCurrencyBlamesTheCurrency() async {
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
            throw ServerErrors.make(.planCurrencyLocked, status: 409)
        }))

        viewModel.draft.currency = "JPY"
        await viewModel.save()

        #expect(viewModel.problem(for: .currency) != nil)
        #expect(viewModel.saveProblem == nil)
    }

    @Test func serverFieldErrorsLandOnTheirField() async {
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
            throw ServerErrors.invalidField("destination")
        }))

        viewModel.draft.destination = "Somewhere\u{200B}"
        await viewModel.save()
        #expect(viewModel.problem(for: .destination) == "invalid")

        viewModel.draft.destination = "Somewhere"
        #expect(viewModel.problem(for: .destination) == nil)
    }

    @Test func aMemberIsToldOnlyTheOwnerEdits() async {
        let viewModel = makeViewModel(settings: MockPlanSettingsRepository(onUpdate: { _ throws(APIError) in
            throw ServerErrors.make(.forbidden, status: 403)
        }))

        viewModel.draft.title = "Mine"
        await viewModel.save()

        #expect(viewModel.saveProblem != nil)
    }
}
