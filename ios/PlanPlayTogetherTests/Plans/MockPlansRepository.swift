import Foundation
import os
@testable import PlanPlayTogether

final class MockPlansRepository: PlansRepository {
    typealias PageHandler = @Sendable (PageRequest) async throws(APIError) -> CursorPage<PlanSummary>
    typealias CreateHandler = @Sendable (CreatePlanBody) async throws(APIError) -> PlanDetail
    typealias PlanHandler = @Sendable (String) async throws(APIError) -> PlanDetail
    typealias MembersHandler = @Sendable (String) async throws(APIError) -> [PlanMember]
    typealias SeenHandler = @Sendable (PlanSeenSection) async -> Void

    struct Log: Sendable {
        var pages: [PageRequest] = []
        /// The order of each date-ordered request (`nil` for the plain one), in the same sequence as `pages`.
        var orders: [PlanListOrder?] = []
        var created: [CreatePlanBody] = []
        var createKeys: [IdempotencyKey] = []
        var planLoads = 0
        var memberLoads = 0
        var seen: [PlanSeenSection] = []
    }

    private let onPage: PageHandler
    private let onCreate: CreateHandler
    private let onPlan: PlanHandler
    private let onMembers: MembersHandler
    private let onSeen: SeenHandler
    private let log = OSAllocatedUnfairLock(initialState: Log())

    init(
        onPage: @escaping PageHandler = { _ throws(APIError) in CursorPage(items: [PlanFixtures.lisbon], nextCursor: nil) },
        onCreate: @escaping CreateHandler = { _ throws(APIError) in PlanFixtures.lisbonDetail },
        onPlan: @escaping PlanHandler = { _ throws(APIError) in PlanFixtures.lisbonDetail },
        onMembers: @escaping MembersHandler = { _ throws(APIError) in PlanFixtures.members },
        onSeen: @escaping SeenHandler = { _ in }
    ) {
        self.onPage = onPage
        self.onCreate = onCreate
        self.onPlan = onPlan
        self.onMembers = onMembers
        self.onSeen = onSeen
    }

    var calls: Log { log.withLock { $0 } }

    func plans(_ page: PageRequest) async throws(APIError) -> CursorPage<PlanSummary> {
        log.withLock {
            $0.pages.append(page)
            $0.orders.append(nil)
        }
        return try await onPage(page)
    }

    func plans(_ page: PageRequest, order: PlanListOrder) async throws(APIError) -> CursorPage<PlanSummary> {
        log.withLock {
            $0.pages.append(page)
            $0.orders.append(order)
        }
        return try await onPage(page)
    }

    func createPlan(_ body: CreatePlanBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> PlanDetail {
        log.withLock {
            $0.created.append(body)
            $0.createKeys.append(idempotencyKey)
        }
        return try await onCreate(body)
    }

    func plan(id: String) async throws(APIError) -> PlanDetail {
        log.withLock { $0.planLoads += 1 }
        return try await onPlan(id)
    }

    func markSeen(planId: String, section: PlanSeenSection) async throws(APIError) {
        log.withLock { $0.seen.append(section) }
        await onSeen(section)
    }

    func members(planId: String) async throws(APIError) -> [PlanMember] {
        log.withLock { $0.memberLoads += 1 }
        return try await onMembers(planId)
    }
}
