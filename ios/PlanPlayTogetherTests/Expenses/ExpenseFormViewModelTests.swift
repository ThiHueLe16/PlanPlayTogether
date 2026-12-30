import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct ExpenseFormViewModelTests {
    private final class Saved {
        var expenses: [ExpenseDetail] = []
    }

    private func makeViewModel(
        mode: ExpenseFormMode = .create(eventId: nil),
        repository: MockExpensesRepository = MockExpensesRepository(),
        uploader: MockMediaUploader = MockMediaUploader(),
        role: PlanRole = .owner,
        saved: Saved = Saved()
    ) -> ExpenseFormViewModel {
        ExpenseFormViewModel(
            mode: mode, context: ExpenseTestData.context(myRole: role),
            services: ExpenseTestData.services(repository: repository, uploader: uploader),
            locale: ExpenseTestData.en,
            onSaved: { saved.expenses.append($0) })
    }

    @Test func aNewExpenseIsPaidByMeAndSharedByEveryActiveMember() async {
        let members = ExpenseFixtures.members + [PlanMember(
            user: UserSummary(id: "u-left", displayName: "Old friend", isFormerMember: true), role: .member,
            status: .left, joinedAt: .now, leftAt: .now)]
        let viewModel = makeViewModel(repository: MockExpensesRepository(onMembers: { () throws(APIError) in members }))

        await viewModel.start()

        #expect(viewModel.draft.paidBy == ExpenseTestData.anna)
        #expect(viewModel.draft.participants == [ExpenseTestData.anna, ExpenseTestData.ben, ExpenseTestData.maya])
        #expect(viewModel.members.value?.map(\.id) == [ExpenseTestData.anna, ExpenseTestData.ben, ExpenseTestData.maya])
        #expect(viewModel.events == ExpenseFixtures.events)
    }

    @Test func anotherCurrencyFetchesTheReferenceRate() async {
        let repository = MockExpensesRepository()
        let viewModel = makeViewModel(repository: repository)
        await viewModel.start()
        #expect(repository.calls.rateRequests.isEmpty)

        await viewModel.setCurrency("JPY")

        #expect(repository.calls.rateRequests == ["JPY>EUR"])
        #expect(viewModel.draft.rateText == "0.0061")
        #expect(viewModel.draft.fx(planCurrency: "EUR")?.source == .suggested)

        viewModel.draft.amountText = "3000"
        #expect(viewModel.convertedTotal == ExpenseFixtures.eur(1_830))

        await viewModel.setCurrency("EUR")
        #expect(viewModel.draft.rateText.isEmpty)
        #expect(!viewModel.needsRate)
    }

    @Test func withoutAReferenceRateTheUserTypesOne() async {
        let viewModel = makeViewModel(repository: MockExpensesRepository(onRate: { _, _ throws(APIError) in nil }))
        await viewModel.start()

        await viewModel.setCurrency("VND")

        #expect(viewModel.noSuggestion)
        #expect(viewModel.draft.rateText.isEmpty)
    }

    @Test func aNewExpenseIsSentWithTheSameKeyOnEveryTry() async {
        let attempts = CallCounter()
        let repository = MockExpensesRepository(onCreate: { _ throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw .transport(.networkConnectionLost) }
            return ExpenseFixtures.dinnerDetail
        })
        let saved = Saved()
        let viewModel = makeViewModel(repository: repository, saved: saved)
        await viewModel.start()
        viewModel.draft.title = "Taxi"
        viewModel.draft.amountText = "30"

        await viewModel.save()
        #expect(viewModel.saveProblem != nil)
        await viewModel.save()

        let keys = repository.calls.createKeys
        #expect(keys.count == 2 && keys[0] == keys[1])
        #expect(repository.calls.created.first?.original == ExpenseFixtures.eur(3_000))
        #expect(saved.expenses == [ExpenseFixtures.dinnerDetail])
    }

    @Test func nothingIsSentWhileTheFormHasProblems() async {
        let repository = MockExpensesRepository()
        let viewModel = makeViewModel(repository: repository)
        await viewModel.start()

        await viewModel.save()

        #expect(repository.calls.created.isEmpty)
        #expect(viewModel.problem(for: .title) != nil)
        #expect(viewModel.problem(for: .amount) != nil)
    }

    @Test func anEarlierTryThatWentThroughKeepsTheFormOpenAndSaysSo() async {
        let saved = Saved()
        let viewModel = makeViewModel(
            repository: MockExpensesRepository(onCreate: { _ throws(APIError) in
                throw ServerErrors.make(.idempotencyKeyReused, status: 422)
            }),
            saved: saved)
        await viewModel.start()
        viewModel.draft.title = "Taxi"
        viewModel.draft.amountText = "30"

        await viewModel.save()

        #expect(saved.expenses.isEmpty)
        #expect(viewModel.saveProblem?.contains("earlier try") == true)
    }

    @Test func aRateTypedWhileTheSuggestionLoadsIsKept() async {
        let gate = Gate()
        let viewModel = makeViewModel(repository: MockExpensesRepository(onRate: { _, _ throws(APIError) in
            await gate.pass()
            return ExpenseFixtures.suggestion
        }))
        await viewModel.start()

        let changing = Task { await viewModel.setCurrency("JPY") }
        await gate.waitUntilReached()
        viewModel.draft.rateText = "0.007"
        gate.open()
        await changing.value

        #expect(viewModel.draft.rateText == "0.007")
        #expect(viewModel.suggestion == ExpenseFixtures.suggestion)
        #expect(viewModel.draft.fx(planCurrency: "EUR")?.source == .manual)
    }

    @Test func aNewFormAsksBeforeLosingAnyChange() async {
        let viewModel = makeViewModel()
        await viewModel.start()
        #expect(!viewModel.hasChanges)

        viewModel.toggleParticipant(ExpenseTestData.maya)
        #expect(viewModel.hasChanges)
        viewModel.toggleParticipant(ExpenseTestData.maya)
        #expect(!viewModel.hasChanges)

        viewModel.draft.paidBy = ExpenseTestData.ben
        #expect(viewModel.hasChanges)
        viewModel.draft.paidBy = ExpenseTestData.anna
        #expect(!viewModel.hasChanges)

        viewModel.draft.receiptMediaId = "m1"
        #expect(viewModel.hasChanges)
    }

    @Test func anEditSendsTheWholeExpenseWithItsVersion() async throws {
        let repository = MockExpensesRepository()
        let viewModel = makeViewModel(mode: .edit(ExpenseFixtures.dinnerDetail), repository: repository)
        await viewModel.start()
        #expect(!viewModel.hasChanges)

        viewModel.draft.title = "Dinner + tip"
        await viewModel.save()

        let body = try #require(repository.calls.updated.first)
        #expect(body.version == 0)
        #expect(body.title == "Dinner + tip")
        #expect(body.eventId == "ev-dinner")
        #expect(body.participants.count == 3)
    }

    @Test func aVersionConflictKeepsMyChangesOnTheirVersion() async throws {
        let theirs = ExpenseTestData.detail(version: 1, paidBy: ExpenseFixtures.ben)
        let repository = MockExpensesRepository(
            onExpense: { _ throws(APIError) in theirs },
            onUpdate: { body throws(APIError) in
                if body.version == 0 { throw ServerErrors.make(.versionConflict, status: 409) }
                return theirs
            })
        let viewModel = makeViewModel(mode: .edit(ExpenseFixtures.dinnerDetail), repository: repository)
        await viewModel.start()
        viewModel.draft.title = "Dinner + tip"

        await viewModel.save()

        #expect(viewModel.conflictNotice != nil)
        #expect(viewModel.draft.title == "Dinner + tip")
        #expect(viewModel.draft.paidBy == ExpenseTestData.ben)

        await viewModel.save()
        #expect(repository.calls.updated.last?.version == 1)
        #expect(viewModel.conflictNotice == nil)
    }

    @Test func serverProblemsLandOnTheirFields() async {
        let attempts = CallCounter()
        let repository = MockExpensesRepository(onCreate: { _ throws(APIError) in
            attempts.increment()
            switch attempts.value {
            case 1: throw ServerErrors.make(.splitSumMismatch, status: 422)
            case 2: throw ServerErrors.invalidField("participants[1].amountMinor")
            default: throw ServerErrors.make(.eventNotFound, status: 404)
            }
        })
        let viewModel = makeViewModel(repository: repository)
        await viewModel.start()
        viewModel.draft.title = "Taxi"
        viewModel.draft.amountText = "30"

        await viewModel.save()
        #expect(viewModel.problem(for: .split) == "The amounts must add up to the total in EUR.")
        viewModel.draft.amountText = "31"
        #expect(viewModel.problem(for: .split) == nil)

        await viewModel.save()
        #expect(viewModel.problem(for: .split) == "invalid")

        await viewModel.save()
        #expect(viewModel.problem(for: .event)?.contains("deleted") == true)
    }

    @Test func someoneWhoLeftIsDroppedFromTheSplit() async {
        let attempts = CallCounter()
        let repository = MockExpensesRepository(
            onCreate: { _ throws(APIError) in throw ServerErrors.make(.participantNotMember, status: 422) },
            onMembers: { () throws(APIError) in
                attempts.increment()
                return attempts.value == 1 ? ExpenseFixtures.members : Array(ExpenseFixtures.members.prefix(2))
            })
        let viewModel = makeViewModel(repository: repository)
        await viewModel.start()
        viewModel.draft.title = "Taxi"
        viewModel.draft.amountText = "30"

        await viewModel.save()

        #expect(viewModel.draft.participants == [ExpenseTestData.anna, ExpenseTestData.ben])
        #expect(viewModel.problem(for: .participants) != nil)
    }

    @Test func switchingToAmountsStartsFromTheEqualSplit() async {
        let viewModel = makeViewModel()
        await viewModel.start()
        viewModel.draft.title = "Taxi"
        viewModel.draft.amountText = "10"

        viewModel.setSplitType(.exact)

        #expect(viewModel.draft.exactTexts == [
            ExpenseTestData.anna: "3.34", ExpenseTestData.ben: "3.33", ExpenseTestData.maya: "3.33",
        ])
        #expect(viewModel.exactSum == 1_000)
    }

    @Test func aReceiptIsUploadedAndSent() async throws {
        let uploader = MockMediaUploader()
        let repository = MockExpensesRepository()
        let viewModel = makeViewModel(repository: repository, uploader: uploader)
        await viewModel.start()
        viewModel.draft.title = "Taxi"
        viewModel.draft.amountText = "30"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("receipt-\(UUID().uuidString).jpg")
        FileManager.default.createFile(atPath: file.path, contents: Data([0xFF]))

        await viewModel.attachReceipt(file: file)
        await viewModel.save()

        #expect(uploader.kinds == [.receipt])
        #expect(repository.calls.created.first?.receiptMediaId == "m1")
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func withAFormerMemberOnlyTheTitleEventAndReceiptChange() async {
        let expense = ExpenseTestData.detail(splits: ExpenseFixtures.dinnerDetail.splits.map { split in
            split.user.id == ExpenseTestData.maya
                ? ExpenseSplit(user: UserSummary(id: split.user.id, displayName: "Maya", isFormerMember: true),
                               share: split.share, sharesWeight: nil)
                : split
        })
        let viewModel = makeViewModel(
            mode: .edit(expense),
            repository: MockExpensesRepository(onMembers: { () throws(APIError) in Array(ExpenseFixtures.members.prefix(2)) }))
        await viewModel.start()

        #expect(viewModel.isMoneyLocked)
        #expect(viewModel.members.value?.map(\.id) == [ExpenseTestData.anna, ExpenseTestData.ben, ExpenseTestData.maya])
        #expect(!viewModel.isActive(ExpenseTestData.maya))
        viewModel.toggleParticipant(ExpenseTestData.maya)   // taking her out is still possible in the draft…
        viewModel.toggleParticipant(ExpenseTestData.maya)   // …but she can't be added back
        #expect(!viewModel.draft.participants.contains(ExpenseTestData.maya))
    }
}
