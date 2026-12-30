import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct SettlementDetailViewModelTests {
    /// Counts the reloads the detail asked for.
    private final class ChangeRecorder {
        var changed: [Settlement] = []
    }

    private func makeViewModel(
        _ settlement: Settlement = SettlementFixtures.pendingFromBen,
        repository: MockSettlementsRepository = MockSettlementsRepository(),
        me: String? = SettlementTestData.anna,
        recorder: ChangeRecorder = ChangeRecorder()
    ) async -> SettlementDetailViewModel {
        let viewModel = SettlementDetailViewModel(
            settlement: settlement, context: SettlementFixtures.context,
            services: SettlementTestData.services(repository: repository, me: me),
            confirmKey: IdempotencyKey("k-confirm"), rejectKey: IdempotencyKey("k-reject"),
            onChanged: { recorder.changed.append($0) })
        await viewModel.start()
        return viewModel
    }

    @Test func theCreditorDecidesAndTheDebtorCancels() async {
        let mine = await makeViewModel(SettlementFixtures.pendingFromBen)
        #expect(mine.isCreditor)
        #expect(mine.canDecide)
        #expect(!mine.canCancel)

        let sent = await makeViewModel(SettlementTestData.pendingToMaya)
        #expect(sent.isDebtor)
        #expect(sent.canCancel)
        #expect(!sent.canDecide)

        let others = await makeViewModel(SettlementFixtures.pendingFromBen, me: SettlementTestData.maya)
        #expect(!others.canDecide)
        #expect(!others.canCancel)
    }

    @Test func nothingIsOfferedOnceDecided() async {
        let viewModel = await makeViewModel(SettlementFixtures.confirmedToMaya)

        #expect(!viewModel.canDecide)
        #expect(!viewModel.canCancel)
    }

    @Test func confirmingShowsTheNewStateAndReloadsBehind() async {
        let recorder = ChangeRecorder()
        let viewModel = await makeViewModel(recorder: recorder)

        await viewModel.confirm()

        #expect(viewModel.settlement.status == .confirmed)
        #expect(!viewModel.canDecide)
        #expect(recorder.changed.map(\.status) == [.confirmed])
    }

    @Test func aConfirmRetryReusesItsKey() async {
        let attempts = CallCounter()
        let repository = MockSettlementsRepository(onConfirm: { _ throws(APIError) in
            attempts.increment()
            if attempts.value == 1 { throw .transport(.timedOut) }
            return SettlementTestData.decided(SettlementFixtures.pendingFromBen, as: .confirmed)
        })
        let viewModel = await makeViewModel(repository: repository)

        await viewModel.confirm()
        #expect(viewModel.problem != nil)
        await viewModel.confirm()

        #expect(repository.calls.confirmKeys == ["k-confirm", "k-confirm"])
        #expect(viewModel.settlement.status == .confirmed)
    }

    @Test func alreadyDecidedElsewhereSaysSoAndReloads() async {
        let recorder = ChangeRecorder()
        let repository = MockSettlementsRepository(
            onList: { _, _ throws(APIError) in CursorPage(items: [], nextCursor: nil) },
            onConfirm: { _ throws(APIError) in throw ServerErrors.make(.invalidSettlementTransition, status: 409) })
        let viewModel = await makeViewModel(repository: repository, recorder: recorder)

        await viewModel.confirm()

        #expect(viewModel.isGone)   // not in the list any more
        #expect(!viewModel.canDecide)
        #expect(viewModel.problem?.contains("already") == true)
        #expect(recorder.changed.count == 1)
    }

    @Test func aRejectionNeedsAReason() async {
        let repository = MockSettlementsRepository()
        let viewModel = await makeViewModel(repository: repository)

        let rejected = await viewModel.reject(reason: "   ")

        #expect(!rejected)
        #expect(viewModel.rejectProblem != nil)
        #expect(repository.calls.rejects.isEmpty)
        #expect(await !viewModel.reject(reason: String(repeating: "a", count: 501)))
    }

    @Test func rejectsWithATrimmedReasonAndItsKey() async {
        let repository = MockSettlementsRepository()
        let viewModel = await makeViewModel(repository: repository)

        let rejected = await viewModel.reject(reason: "  Nothing arrived  ")

        #expect(rejected)
        #expect(repository.calls.rejects.map(\.reason) == ["Nothing arrived"])
        #expect(repository.calls.rejects.map(\.key) == ["k-reject"])
        #expect(viewModel.settlement.status == .rejected)
    }

    @Test func aFailedRejectionStaysInTheSheet() async {
        let repository = MockSettlementsRepository(onReject: { _ throws(APIError) in throw .transport(.notConnectedToInternet) })
        let viewModel = await makeViewModel(repository: repository)

        let rejected = await viewModel.reject(reason: "Nothing arrived")

        #expect(!rejected)
        #expect(viewModel.rejectProblem != nil)
        #expect(viewModel.problem == nil)
    }

    @Test func aRejectionOfSomethingGoneClosesTheSheet() async {
        let repository = MockSettlementsRepository(onReject: { _ throws(APIError) in
            throw ServerErrors.make(.settlementNotFound, status: 404)
        })
        let viewModel = await makeViewModel(repository: repository)

        let closes = await viewModel.reject(reason: "Nothing arrived")

        #expect(closes)
        #expect(viewModel.isGone)
        #expect(viewModel.problem == "This payment no longer exists.")
    }

    @Test func theDebtorCancels() async {
        let repository = MockSettlementsRepository()
        let viewModel = await makeViewModel(SettlementTestData.pendingToMaya, repository: repository)

        await viewModel.cancel()

        #expect(repository.calls.cancels == ["s-mine"])
        #expect(viewModel.settlement.status == .cancelled)
    }

    @Test func forbiddenNamesWhoMayAct() async {
        let repository = MockSettlementsRepository(onCancel: { _ throws(APIError) in
            throw ServerErrors.make(.forbidden, status: 403)
        })
        let viewModel = await makeViewModel(SettlementTestData.pendingToMaya, repository: repository)

        await viewModel.cancel()

        #expect(viewModel.problem == "Only Anna Berg can cancel this payment.")
    }

    @Test func noActionsUntilIKnowWhoIAm() async {
        let viewModel = await makeViewModel(me: nil)

        #expect(viewModel.startProblem != nil)
        #expect(!viewModel.canDecide)
        #expect(!viewModel.canCancel)
    }

    @Test func alreadyDecidedElsewhereShowsTheRealState() async {
        let repository = MockSettlementsRepository(
            onList: { _, _ throws(APIError) in
                CursorPage(items: [SettlementTestData.decided(SettlementFixtures.pendingFromBen, as: .cancelled)], nextCursor: nil)
            },
            onConfirm: { _ throws(APIError) in throw ServerErrors.make(.invalidSettlementTransition, status: 409) })
        let viewModel = await makeViewModel(repository: repository)

        await viewModel.confirm()

        #expect(viewModel.settlement.status == .cancelled)
        #expect(!viewModel.isOutdated)
        #expect(viewModel.statusLabel == "Cancelled")
        #expect(viewModel.problem?.contains("already") == true)
        #expect(!viewModel.canDecide)
    }

    @Test func refreshingGetsANewProofLinkOrSaysItsGone() async {
        let fresh = Settlement(
            id: "s-pending", from: SettlementFixtures.ben, to: SettlementFixtures.anna, amount: SettlementFixtures.eur(2_000),
            proofUrl: URL(string: "https://example.com/new.jpg"), status: .pendingConfirmation,
            createdAt: SettlementFixtures.pendingFromBen.createdAt)
        let found = await makeViewModel(repository: MockSettlementsRepository(onList: { _, _ throws(APIError) in
            CursorPage(items: [fresh], nextCursor: nil)
        }))
        await found.refresh()
        #expect(found.settlement.proofUrl == fresh.proofUrl)
        #expect(found.canDecide)

        let gone = await makeViewModel(repository: MockSettlementsRepository(onList: { _, _ throws(APIError) in
            CursorPage(items: [], nextCursor: nil)
        }))
        await gone.refresh()
        #expect(gone.isGone)
        #expect(gone.statusLabel == "No longer available")
        #expect(!gone.canDecide)
    }
}
