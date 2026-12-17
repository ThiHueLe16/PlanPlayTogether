import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct CreatePlanViewModelTests {
    private static let today = CalendarDate("2026-12-12")!
    private let created = CreatedPlans()

    private func makeViewModel(
        _ repository: MockPlansRepository = MockPlansRepository(),
        uploader: MockMediaUploader = MockMediaUploader(),
        locale: Locale = Locale(identifier: "de_DE")
    ) -> CreatePlanViewModel {
        let created = created
        return CreatePlanViewModel(
            repository: repository, uploader: uploader, today: Self.today, locale: locale,
            onCreated: { created.add($0) })
    }

    @Test func startsTodayInTheLocalesCurrency() {
        #expect(makeViewModel(locale: Locale(identifier: "ja_JP")).draft.currency == "JPY")
        #expect(makeViewModel(locale: Locale(identifier: "de_DE")).draft.currency == "EUR")
        let viewModel = makeViewModel(locale: Locale(identifier: "en_US"))
        #expect(viewModel.draft.currency == "USD")
        #expect(viewModel.draft.startDate == Self.today)
        #expect(viewModel.draft.endDate == Self.today)
    }

    @Test func problemsShowOnlyAfterTheFirstTry() async {
        let repository = MockPlansRepository()
        let viewModel = makeViewModel(repository)

        #expect(viewModel.problem(for: .title) == nil)
        await viewModel.save()

        #expect(viewModel.problem(for: .title) != nil)
        #expect(repository.calls.created.isEmpty)
    }

    @Test func createsAndHandsOverThePlan() async {
        let repository = MockPlansRepository()
        let viewModel = makeViewModel(repository)
        viewModel.draft.title = " Lisbon "
        viewModel.setStartDate(CalendarDate("2026-12-20")!)

        await viewModel.save()

        #expect(repository.calls.created.map(\.title) == ["Lisbon"])
        #expect(repository.calls.created.first?.endDate == CalendarDate("2026-12-20"))
        #expect(repository.calls.created.first?.coverMediaId == nil)
        #expect(created.plans == [PlanFixtures.lisbonDetail])
    }

    @Test func aDoubleTapCreatesOnePlan() async {
        let gate = Gate()
        let repository = MockPlansRepository(onCreate: { _ throws(APIError) in
            await gate.pass()
            return PlanFixtures.lisbonDetail
        })
        let viewModel = makeViewModel(repository)
        viewModel.draft.title = "Lisbon"

        let first = Task { await viewModel.save() }
        await gate.waitUntilReached()
        #expect(!viewModel.canSave)
        await viewModel.save()
        gate.open()
        await first.value

        #expect(repository.calls.created.count == 1)
    }

    @Test func showsTheServersFieldErrorsOnTheirFields() async {
        let viewModel = makeViewModel(MockPlansRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.invalidField("title")
        }))
        viewModel.draft.title = "Lisbon\u{202E}"

        await viewModel.save()

        #expect(viewModel.problem(for: .title) == "invalid")
        #expect(created.plans.isEmpty)
        viewModel.draft.title = "Lisbon"
        #expect(viewModel.problem(for: .title) == nil)
    }

    @Test func uploadsTheCoverAndReusesItOnRetry() async {
        let calls = CallCounter()
        let repository = MockPlansRepository(onCreate: { _ throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw .transport(.timedOut) }
            return PlanFixtures.lisbonDetail
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(repository, uploader: uploader)
        viewModel.draft.title = "Lisbon"
        viewModel.setCover(Data([1]))

        await viewModel.save()
        #expect(viewModel.saveProblem != nil)
        await viewModel.save()

        #expect(uploader.kinds == [.planCover])
        #expect(repository.calls.created.map(\.coverMediaId) == ["m1", "m1"])
        #expect(created.plans.count == 1)
    }

    @Test func anUnusableCoverIsUploadedAgain() async {
        let calls = CallCounter()
        let repository = MockPlansRepository(onCreate: { _ throws(APIError) in
            calls.increment()
            if calls.value == 1 { throw ServerErrors.make(.mediaNotReady, status: 422) }
            return PlanFixtures.lisbonDetail
        })
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(repository, uploader: uploader)
        viewModel.draft.title = "Lisbon"
        viewModel.setCover(Data([1]))

        await viewModel.save()
        #expect(viewModel.problem(for: .coverMediaId) != nil)
        await viewModel.save()

        #expect(repository.calls.created.map(\.coverMediaId) == ["m1", "m2"])
    }

    @Test func aFailedCoverUploadCreatesNothing() async {
        let repository = MockPlansRepository()
        let viewModel = makeViewModel(repository, uploader: MockMediaUploader { _ throws(MediaUploadError) in
            throw .tooLarge
        })
        viewModel.draft.title = "Lisbon"
        viewModel.setCover(Data([1]))

        await viewModel.save()

        #expect(viewModel.problem(for: .coverMediaId) != nil)
        #expect(repository.calls.created.isEmpty)
        viewModel.setCover(nil)
        await viewModel.save()
        #expect(repository.calls.created.count == 1)
    }

    @Test func editingAFieldClearsOnlyItsOwnServerError() async {
        let viewModel = makeViewModel(MockPlansRepository(), uploader: MockMediaUploader { _ throws(MediaUploadError) in
            throw .tooLarge
        })
        viewModel.draft.title = "Lisbon"
        viewModel.setCover(Data([1]))
        await viewModel.save()
        #expect(viewModel.problem(for: .coverMediaId) != nil)

        viewModel.draft.title = "Lisbon trip"

        #expect(viewModel.problem(for: .coverMediaId) != nil)
    }

    @Test func waitsForAPickedCoverToLoad() {
        let viewModel = makeViewModel()
        viewModel.draft.title = "Lisbon"

        viewModel.beginCoverLoad()
        #expect(!viewModel.canSave)
        viewModel.coverFailedToLoad()
        #expect(viewModel.canSave)
        #expect(viewModel.problem(for: .coverMediaId) != nil)
    }

    @Test func movingTheStartPastTheEndMovesTheEnd() {
        let viewModel = makeViewModel()
        viewModel.draft.endDate = CalendarDate("2026-12-14")!

        viewModel.setStartDate(CalendarDate("2026-12-13")!)
        #expect(viewModel.draft.endDate == CalendarDate("2026-12-14"))
        viewModel.setStartDate(CalendarDate("2026-12-16")!)
        #expect(viewModel.draft.endDate == CalendarDate("2026-12-16"))
    }
}

/// Plans handed to `onCreated` / `onJoined`.
@MainActor
final class CreatedPlans {
    private(set) var plans: [PlanDetail] = []

    func add(_ plan: PlanDetail) {
        plans.append(plan)
    }
}
