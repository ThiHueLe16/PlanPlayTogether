import Foundation
import os

/// For SwiftUI previews and sample data: the fixture plan's money. Expenses added, edited or deleted here are kept
/// in memory while the app runs, so the list shows them (balances stay the fixtures'; the one-person plan's total
/// follows what was added). The one-person plan (`ExpenseFixtures.soloPlanId`) has only "me" and nothing spent yet
/// (solo mode).
struct PreviewExpensesRepository: ExpensesRepository {
    private struct Added {
        var planId: String
        var detail: ExpenseDetail
    }

    var page = ExpenseFixtures.page
    /// Newest first. Shared by every copy, like a server.
    private let added = OSAllocatedUnfairLock(initialState: [Added]())
    private let deleted = OSAllocatedUnfairLock(initialState: Set<String>())

    init(page: CursorPage<ExpenseSummary> = ExpenseFixtures.page) {
        self.page = page
    }

    func expenses(planId: String, eventId: String?, page request: PageRequest) async throws(APIError) -> CursorPage<ExpenseSummary> {
        let base = planId == ExpenseFixtures.soloPlanId ? CursorPage(items: [], nextCursor: nil) : page
        guard request.cursor == nil else { return base }
        let mine = added.withLock { $0 }.filter { $0.planId == planId }.map(\.detail.summary)
            .filter { eventId == nil || $0.eventId == eventId }
        let gone = deleted.withLock { $0 }
        let replaced = Set(mine.map(\.id))
        let items = mine + base.items.filter { !replaced.contains($0.id) && !gone.contains($0.id) }
        return CursorPage(items: items, nextCursor: base.nextCursor)
    }

    func expense(id: String) async throws(APIError) -> ExpenseDetail {
        if let stored = added.withLock({ $0 }).first(where: { $0.detail.id == id }) { return stored.detail }
        switch id {
        case ExpenseFixtures.ramen.id: return ExpenseFixtures.ramenDetail
        case ExpenseFixtures.soloDetail.id: return ExpenseFixtures.soloDetail
        default: return ExpenseFixtures.dinnerDetail
        }
    }

    func createExpense(planId: String, _ body: ExpenseBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> ExpenseDetail {
        let detail = makeDetail(
            id: "e-added-\(UUID().uuidString.lowercased())", planId: planId, body, version: 0, createdAt: .now)
        added.withLock { $0.insert(Added(planId: planId, detail: detail), at: 0) }
        return detail
    }

    func updateExpense(id: String, _ body: ExpenseBody) async throws(APIError) -> ExpenseDetail {
        let old = try await expense(id: id)
        let planId = added.withLock { $0 }.first { $0.detail.id == id }?.planId
            ?? (id == ExpenseFixtures.soloDetail.id ? ExpenseFixtures.soloPlanId : ExpenseFixtures.context.planId)
        let detail = makeDetail(
            id: id, planId: planId, body, version: old.summary.version + 1, createdAt: old.summary.createdAt)
        added.withLock { list in
            list.removeAll { $0.detail.id == id }
            list.insert(Added(planId: planId, detail: detail), at: 0)
        }
        return detail
    }

    func deleteExpense(id: String) async throws(APIError) {
        added.withLock { $0.removeAll { $0.detail.id == id } }
        _ = deleted.withLock { $0.insert(id) }
    }

    func balances(planId: String) async throws(APIError) -> Balances {
        planId == ExpenseFixtures.soloPlanId ? ExpenseFixtures.soloBalances : ExpenseFixtures.balances
    }

    func spending(planId: String) async throws(APIError) -> PlanSpending {
        guard planId == ExpenseFixtures.soloPlanId else { return ExpenseFixtures.spending }
        // Alone, everything added is mine and paid by me.
        let total = added.withLock { $0 }.filter { $0.planId == planId }.reduce(Int64(0)) {
            $0 + $1.detail.summary.amount.amountMinor
        }
        let eur = ExpenseFixtures.eur(total)
        return PlanSpending(
            currency: "EUR", total: eur,
            members: [PersonSpending(
                user: ExpenseFixtures.soloMe, share: eur, paidForExpenses: eur, paymentsSent: .zero("EUR"),
                paymentsReceived: .zero("EUR"), paidSoFar: eur, stillToPay: .zero("EUR"), toGetBack: .zero("EUR"),
                owes: [], owedBy: [])])
    }

    func members(planId: String) async throws(APIError) -> [PlanMember] {
        planId == ExpenseFixtures.soloPlanId ? ExpenseFixtures.soloMembers : ExpenseFixtures.members
    }

    func eventOptions(planId: String) async throws(APIError) -> [ExpenseEventOption] { ExpenseFixtures.events }

    func suggestedRate(from: String, to: String) async throws(APIError) -> SuggestedRate? { ExpenseFixtures.suggestion }

    // MARK: Building what the server would answer

    /// Both sample plans are in EUR. Shares are a sample-data approximation (EXACT as typed, otherwise split evenly
    /// with the leftover cents to the first people); the server's split is the one that counts.
    private func makeDetail(
        id: String, planId: String, _ body: ExpenseBody, version: Int, createdAt: Date
    ) -> ExpenseDetail {
        let people = (planId == ExpenseFixtures.soloPlanId ? ExpenseFixtures.soloMembers : ExpenseFixtures.members)
            .map(\.user)
        func user(_ id: String) -> UserSummary {
            people.first { $0.id == id } ?? UserSummary(id: id, displayName: "Someone")
        }
        let amount = body.fx.flatMap { FxConversion.convert(body.original, rate: $0.rate, to: "EUR") } ?? body.original
        let count = Int64(max(body.participants.count, 1))
        let splits = body.participants.enumerated().map { index, participant in
            let even = amount.amountMinor / count + (Int64(index) < amount.amountMinor % count ? 1 : 0)
            return ExpenseSplit(
                user: user(participant.userId),
                share: ExpenseFixtures.eur(participant.amountMinor ?? even), sharesWeight: participant.shares)
        }
        let me = PreviewCurrentUserProvider().id
        let event = ExpenseFixtures.events.first { $0.id == body.eventId }
        let summary = ExpenseSummary(
            id: id, title: body.title, paidBy: user(body.paidBy), amount: amount, original: body.original,
            fx: body.fx ?? ExpenseFixtures.identityFx, eventId: event?.id, eventTitle: event?.title,
            participantCount: splits.count, myShare: splits.first { $0.user.id == me }?.share,
            createdAt: createdAt, version: version)
        return ExpenseDetail(
            summary: summary, splitType: body.splitType, splits: splits, receiptMediaId: body.receiptMediaId,
            receiptUrl: nil, createdBy: user(me))
    }
}
