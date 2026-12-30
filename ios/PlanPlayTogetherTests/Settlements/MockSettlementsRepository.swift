import Foundation
import os
@testable import PlanPlayTogether

/// Answers with the fixture plan's payments unless a handler says otherwise; records what was asked and sent.
final class MockSettlementsRepository: SettlementsRepository {
    typealias PairHandler = @Sendable (String) async throws(APIError) -> PairwiseBalance
    typealias ListHandler = @Sendable (SettlementStatus?, PageRequest) async throws(APIError) -> CursorPage<Settlement>
    typealias CreateHandler = @Sendable (CreateSettlementBody) async throws(APIError) -> Settlement
    typealias DecideHandler = @Sendable (String) async throws(APIError) -> Settlement

    struct Log: Sendable {
        var pairLoads: [String] = []
        var lists: [(status: SettlementStatus?, page: PageRequest)] = []
        var created: [CreateSettlementBody] = []
        var createKeys: [String] = []
        var confirmKeys: [String] = []
        var rejects: [(reason: String, key: String)] = []
        var cancels: [String] = []
    }

    private let onPair: PairHandler
    private let onList: ListHandler
    private let onCreate: CreateHandler
    private let onConfirm: DecideHandler
    private let onReject: DecideHandler
    private let onCancel: DecideHandler
    private let log = OSAllocatedUnfairLock(initialState: Log())

    init(
        onPair: @escaping PairHandler = { userId throws(APIError) in
            userId == SettlementFixtures.maya.id ? SettlementFixtures.withMaya : SettlementFixtures.withBen
        },
        onList: @escaping ListHandler = { status, _ throws(APIError) in
            let items = SettlementFixtures.page.items.filter { status == nil || $0.status == status }
            return CursorPage(items: items, nextCursor: nil)
        },
        onCreate: @escaping CreateHandler = { body throws(APIError) in SettlementTestData.sent(body) },
        onConfirm: @escaping DecideHandler = { _ throws(APIError) in
            SettlementTestData.decided(SettlementFixtures.pendingFromBen, as: .confirmed)
        },
        onReject: @escaping DecideHandler = { _ throws(APIError) in
            SettlementTestData.decided(SettlementFixtures.pendingFromBen, as: .rejected)
        },
        onCancel: @escaping DecideHandler = { _ throws(APIError) in
            SettlementTestData.decided(SettlementTestData.pendingToMaya, as: .cancelled)
        }
    ) {
        self.onPair = onPair
        self.onList = onList
        self.onCreate = onCreate
        self.onConfirm = onConfirm
        self.onReject = onReject
        self.onCancel = onCancel
    }

    var calls: Log { log.withLock { $0 } }

    func pairwise(planId: String, userId: String) async throws(APIError) -> PairwiseBalance {
        log.withLock { $0.pairLoads.append(userId) }
        return try await onPair(userId)
    }

    func settlements(planId: String, status: SettlementStatus?, page: PageRequest) async throws(APIError) -> CursorPage<Settlement> {
        log.withLock { $0.lists.append((status, page)) }
        return try await onList(status, page)
    }

    func create(planId: String, _ body: CreateSettlementBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement {
        log.withLock {
            $0.created.append(body)
            $0.createKeys.append(idempotencyKey.value)
        }
        return try await onCreate(body)
    }

    func confirm(id: String, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement {
        log.withLock { $0.confirmKeys.append(idempotencyKey.value) }
        return try await onConfirm(id)
    }

    func reject(id: String, reason: String, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement {
        log.withLock { $0.rejects.append((reason, idempotencyKey.value)) }
        return try await onReject(id)
    }

    func cancel(id: String) async throws(APIError) -> Settlement {
        log.withLock { $0.cancels.append(id) }
        return try await onCancel(id)
    }
}
