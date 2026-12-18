import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct SettleUpViewModelTests {
    private let owed = SettlementFixtures.eur(1_450)

    /// Records what the sheet was closed with.
    private final class DoneRecorder {
        var notices: [String?] = []
    }

    private func makeViewModel(
        repository: MockSettlementsRepository = MockSettlementsRepository(),
        uploader: MockMediaUploader = MockMediaUploader(),
        key: IdempotencyKey = IdempotencyKey("k-sheet"),
        recorder: DoneRecorder = DoneRecorder()
    ) -> SettleUpViewModel {
        SettleUpViewModel(
            context: SettlementFixtures.context, creditor: SettlementFixtures.maya, owed: owed,
            services: SettlementTestData.services(repository: repository, uploader: uploader),
            locale: SettlementTestData.en, idempotencyKey: key,
            onDone: { notice in recorder.notices.append(notice) })
    }

    private func attachProof(_ viewModel: SettleUpViewModel) async {
        await viewModel.attachProof(file: FileManager.default.temporaryDirectory.appendingPathComponent("proof-test.jpg"))
    }

    @Test func startsAtTheWholeDebtWithoutChanges() {
        let viewModel = makeViewModel()

        #expect(viewModel.draft.amountText == "14.5")
        #expect(!viewModel.hasChanges)
    }

    @Test func theProofIsUploadedAsAProof() async {
        let uploader = MockMediaUploader()
        let viewModel = makeViewModel(uploader: uploader)

        await attachProof(viewModel)

        #expect(uploader.kinds == [.proof])
        #expect(viewModel.draft.proofMediaId == "m1")
        #expect(viewModel.hasChanges)
    }

    @Test func aFailedUploadSaysSoAndKeepsNoProof() async {
        let viewModel = makeViewModel(uploader: MockMediaUploader { _ throws(MediaUploadError) in throw .tooLarge })

        await attachProof(viewModel)

        #expect(viewModel.draft.proofMediaId == nil)
        #expect(viewModel.proofProblem == "This photo is too large.")
    }

    @Test func nothingIsSentWithoutAProof() async {
        let repository = MockSettlementsRepository()
        let viewModel = makeViewModel(repository: repository)

        await viewModel.send()

        #expect(repository.calls.created.isEmpty)
        #expect(viewModel.problem(for: .proof) != nil)
    }

    @Test func sendsOnceWithTheSheetsKeyAndCloses() async throws {
        let repository = MockSettlementsRepository()
        let recorder = DoneRecorder()
        let viewModel = makeViewModel(repository: repository, recorder: recorder)
        await attachProof(viewModel)
        viewModel.draft.amountText = "10"
        viewModel.draft.note = " Tram "

        await viewModel.send()

        let body = try #require(repository.calls.created.first)
        #expect(body == CreateSettlementBody(
            toUserId: SettlementTestData.maya, amount: SettlementFixtures.eur(1_000), proofMediaId: "m1", note: "Tram"))
        #expect(repository.calls.createKeys == ["k-sheet"])
        #expect(recorder.notices.count == 1)
        #expect(recorder.notices.first == .some(nil))
    }

    @Test func aRetryReusesTheKey() async {
        let attempts = CallCounter()
        let repository = MockSettlementsRepository(onCreate: { body throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw .transport(.timedOut) }
            return SettlementTestData.sent(body)
        })
        let viewModel = makeViewModel(repository: repository)
        await attachProof(viewModel)

        await viewModel.send()
        #expect(viewModel.sendProblem != nil)
        await viewModel.send()

        #expect(repository.calls.createKeys == ["k-sheet", "k-sheet"])
    }

    @Test func aShrunkDebtLowersTheMaximum() async {
        let repository = MockSettlementsRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.make(.settlementExceedsBalance, status: 422, details: .object([
                "owedMinor": .number(800), "requestedMinor": .number(1_450),
            ]))
        })
        let viewModel = makeViewModel(repository: repository)
        await attachProof(viewModel)

        await viewModel.send()

        #expect(viewModel.owed == SettlementFixtures.eur(800))
        #expect(viewModel.problem(for: .amount)?.contains("8.00") == true)
        // The old amount no longer passes the local check either.
        viewModel.draft.amountText = "14.50"
        #expect(viewModel.problem(for: .amount) != nil)
        viewModel.draft.amountText = "8"
        #expect(viewModel.problem(for: .amount) == nil)
    }

    @Test func aDebtThatIsGoneSaysSo() async {
        let repository = MockSettlementsRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.make(.settlementExceedsBalance, status: 422, details: .object(["owedMinor": .number(0)]))
        })
        let viewModel = makeViewModel(repository: repository)
        await attachProof(viewModel)

        await viewModel.send()

        #expect(viewModel.owed.isZero)
        #expect(viewModel.problem(for: .amount)?.contains("anything any more") == true)
    }

    @Test func anAnswerWithoutTheDebtKeepsTheMaximum() async {
        let repository = MockSettlementsRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.make(.settlementExceedsBalance, status: 422)
        })
        let viewModel = makeViewModel(repository: repository)
        await attachProof(viewModel)

        await viewModel.send()

        #expect(viewModel.owed == owed)
        #expect(viewModel.problem(for: .amount) == "Server says no.")
    }

    @Test func aTryStillInProgressAsksToWait() async {
        let repository = MockSettlementsRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.make(.requestInProgress, status: 409)
        })
        let viewModel = makeViewModel(repository: repository)
        await attachProof(viewModel)

        await viewModel.send()

        #expect(viewModel.sendProblem?.contains("still being sent") == true)
    }

    @Test func aPaymentAlreadyWaitingClosesTheSheetWithANotice() async throws {
        let recorder = DoneRecorder()
        let repository = MockSettlementsRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.make(.settlementAlreadyPending, status: 409, details: .object(["settlementId": .string("s-9")]))
        })
        let viewModel = makeViewModel(repository: repository, recorder: recorder)
        await attachProof(viewModel)

        await viewModel.send()

        let notice = try #require(recorder.notices.first ?? nil)
        #expect(notice.contains("already waiting"))
    }

    @Test func aProofThatIsNotReadyMustBePickedAgain() async {
        let repository = MockSettlementsRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.make(.mediaNotReady, status: 422)
        })
        let viewModel = makeViewModel(repository: repository)
        await attachProof(viewModel)

        await viewModel.send()

        #expect(viewModel.draft.proofMediaId == nil)
        #expect(viewModel.problem(for: .proof) == "The screenshot couldn't be attached. Pick it again.")
        // A new screenshot clears the problem.
        await attachProof(viewModel)
        #expect(viewModel.problem(for: .proof) == nil)
    }

    @Test func aReusedKeySaysTheEarlierTryWentThrough() async {
        let repository = MockSettlementsRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.make(.idempotencyKeyReused, status: 422)
        })
        let viewModel = makeViewModel(repository: repository)
        await attachProof(viewModel)

        await viewModel.send()

        #expect(viewModel.sendProblem?.contains("already sent") == true)
    }

    @Test func aCreditorWhoLeftIsSaid() async {
        let repository = MockSettlementsRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.make(.participantNotMember, status: 422)
        })
        let viewModel = makeViewModel(repository: repository)
        await attachProof(viewModel)

        await viewModel.send()

        #expect(viewModel.sendProblem == "Maya Lindqvist is no longer a member of the plan.")
    }

    @Test func fieldErrorsLandUnderTheirFields() async {
        let repository = MockSettlementsRepository(onCreate: { _ throws(APIError) in
            throw ServerErrors.invalidField("note")
        })
        let viewModel = makeViewModel(repository: repository)
        await attachProof(viewModel)

        await viewModel.send()

        #expect(viewModel.problem(for: .note) == "invalid")
        viewModel.draft.note = "shorter"
        #expect(viewModel.problem(for: .note) == nil)
    }
}
