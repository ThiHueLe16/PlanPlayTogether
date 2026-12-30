import Foundation
import os
@testable import PlanPlayTogether

/// Answers with the fixture plan's money unless a handler says otherwise; records what was asked and sent.
final class MockExpensesRepository: ExpensesRepository {
    typealias PageHandler = @Sendable (PageRequest) async throws(APIError) -> CursorPage<ExpenseSummary>
    typealias ExpenseHandler = @Sendable (String) async throws(APIError) -> ExpenseDetail
    typealias SaveHandler = @Sendable (ExpenseBody) async throws(APIError) -> ExpenseDetail
    typealias DeleteHandler = @Sendable (String) async throws(APIError) -> Void
    typealias BalancesHandler = @Sendable () async throws(APIError) -> Balances
    typealias SpendingHandler = @Sendable () async throws(APIError) -> PlanSpending
    typealias MembersHandler = @Sendable () async throws(APIError) -> [PlanMember]
    typealias RateHandler = @Sendable (String, String) async throws(APIError) -> SuggestedRate?

    struct Log: Sendable {
        var pages: [PageRequest] = []
        var eventIds: [String?] = []
        var expenseLoads = 0
        var created: [ExpenseBody] = []
        var createKeys: [String] = []
        var updated: [ExpenseBody] = []
        var deleted: [String] = []
        var balanceLoads = 0
        var spendingLoads = 0
        var memberLoads = 0
        var rateRequests: [String] = []
    }

    private let onPage: PageHandler
    private let onExpense: ExpenseHandler
    private let onCreate: SaveHandler
    private let onUpdate: SaveHandler
    private let onDelete: DeleteHandler
    private let onBalances: BalancesHandler
    private let onSpending: SpendingHandler
    private let onMembers: MembersHandler
    private let onRate: RateHandler
    private let log = OSAllocatedUnfairLock(initialState: Log())

    init(
        onPage: @escaping PageHandler = { _ throws(APIError) in ExpenseFixtures.page },
        onExpense: @escaping ExpenseHandler = { _ throws(APIError) in ExpenseFixtures.dinnerDetail },
        onCreate: @escaping SaveHandler = { _ throws(APIError) in ExpenseFixtures.dinnerDetail },
        onUpdate: @escaping SaveHandler = { _ throws(APIError) in ExpenseFixtures.dinnerDetail },
        onDelete: @escaping DeleteHandler = { _ throws(APIError) in },
        onBalances: @escaping BalancesHandler = { () throws(APIError) in ExpenseFixtures.balances },
        onSpending: @escaping SpendingHandler = { () throws(APIError) in ExpenseFixtures.spending },
        onMembers: @escaping MembersHandler = { () throws(APIError) in ExpenseFixtures.members },
        onRate: @escaping RateHandler = { _, _ throws(APIError) in ExpenseFixtures.suggestion }
    ) {
        self.onPage = onPage
        self.onExpense = onExpense
        self.onCreate = onCreate
        self.onUpdate = onUpdate
        self.onDelete = onDelete
        self.onBalances = onBalances
        self.onSpending = onSpending
        self.onMembers = onMembers
        self.onRate = onRate
    }

    var calls: Log { log.withLock { $0 } }

    func expenses(planId: String, eventId: String?, page: PageRequest) async throws(APIError) -> CursorPage<ExpenseSummary> {
        log.withLock {
            $0.pages.append(page)
            $0.eventIds.append(eventId)
        }
        return try await onPage(page)
    }

    func expense(id: String) async throws(APIError) -> ExpenseDetail {
        log.withLock { $0.expenseLoads += 1 }
        return try await onExpense(id)
    }

    func createExpense(planId: String, _ body: ExpenseBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> ExpenseDetail {
        log.withLock {
            $0.created.append(body)
            $0.createKeys.append(idempotencyKey.value)
        }
        return try await onCreate(body)
    }

    func updateExpense(id: String, _ body: ExpenseBody) async throws(APIError) -> ExpenseDetail {
        log.withLock { $0.updated.append(body) }
        return try await onUpdate(body)
    }

    func deleteExpense(id: String) async throws(APIError) {
        log.withLock { $0.deleted.append(id) }
        try await onDelete(id)
    }

    func balances(planId: String) async throws(APIError) -> Balances {
        log.withLock { $0.balanceLoads += 1 }
        return try await onBalances()
    }

    func spending(planId: String) async throws(APIError) -> PlanSpending {
        log.withLock { $0.spendingLoads += 1 }
        return try await onSpending()
    }

    func members(planId: String) async throws(APIError) -> [PlanMember] {
        log.withLock { $0.memberLoads += 1 }
        return try await onMembers()
    }

    func eventOptions(planId: String) async throws(APIError) -> [ExpenseEventOption] {
        ExpenseFixtures.events
    }

    func suggestedRate(from: String, to: String) async throws(APIError) -> SuggestedRate? {
        log.withLock { $0.rateRequests.append("\(from)>\(to)") }
        return try await onRate(from, to)
    }
}
