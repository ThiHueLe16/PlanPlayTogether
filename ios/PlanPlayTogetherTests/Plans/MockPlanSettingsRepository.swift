import Foundation
import os
@testable import PlanPlayTogether

/// Every call succeeds with fixtures unless a handler says otherwise; records what was sent.
final class MockPlanSettingsRepository: PlanSettingsRepository {
    typealias UpdateHandler = @Sendable (UpdatePlanBody) async throws(APIError) -> PlanDetail
    typealias VoidHandler = @Sendable (String) async throws(APIError) -> Void
    typealias PreviewHandler = @Sendable () async throws(APIError) -> DeletionPreview
    typealias DeleteHandler = @Sendable (String) async throws(APIError) -> DeletionResult
    typealias DeletedHandler = @Sendable () async throws(APIError) -> [DeletedPlan]
    typealias RestoreHandler = @Sendable (String) async throws(APIError) -> PlanDetail
    typealias GuestHandler = @Sendable (String) async throws(APIError) -> PlanMember

    static let deletion = DeletionResult(
        deletedAt: Date(timeIntervalSince1970: 1_800_000_000),
        purgeAfter: Date(timeIntervalSince1970: 1_800_000_000 + 30 * 86_400))

    struct Log: Sendable {
        var updates: [UpdatePlanBody] = []
        var confirmTitles: [String] = []
        var restores: [String] = []
        var leaves = 0
        var removals: [String] = []
        var transfers: [String] = []
        var guestsAdded: [String] = []
        var guestRenames: [String] = []
        var guestRemovals: [String] = []
    }

    private let onUpdate: UpdateHandler
    private let onPreview: PreviewHandler
    private let onDelete: DeleteHandler
    private let onDeleted: DeletedHandler
    private let onRestore: RestoreHandler
    private let onLeave: VoidHandler
    private let onRemove: VoidHandler
    private let onTransfer: VoidHandler
    private let onAddGuest: GuestHandler
    private let onRenameGuest: GuestHandler
    private let onRemoveGuest: VoidHandler
    private let log = OSAllocatedUnfairLock(initialState: Log())

    init(
        onUpdate: @escaping UpdateHandler = { _ throws(APIError) in PlanFixtures.lisbonDetail },
        onPreview: @escaping PreviewHandler = { () throws(APIError) in PlanFixtures.deletionPreview },
        onDelete: @escaping DeleteHandler = { _ throws(APIError) in MockPlanSettingsRepository.deletion },
        onDeleted: @escaping DeletedHandler = { () throws(APIError) in PlanFixtures.deletedPlans },
        onRestore: @escaping RestoreHandler = { _ throws(APIError) in PlanFixtures.lisbonDetail },
        onLeave: @escaping VoidHandler = { _ throws(APIError) in },
        onRemove: @escaping VoidHandler = { _ throws(APIError) in },
        onTransfer: @escaping VoidHandler = { _ throws(APIError) in },
        onAddGuest: @escaping GuestHandler = { name throws(APIError) in MockPlanSettingsRepository.guest(named: name) },
        onRenameGuest: @escaping GuestHandler = { name throws(APIError) in MockPlanSettingsRepository.guest(named: name) },
        onRemoveGuest: @escaping VoidHandler = { _ throws(APIError) in }
    ) {
        self.onAddGuest = onAddGuest
        self.onRenameGuest = onRenameGuest
        self.onRemoveGuest = onRemoveGuest
        self.onUpdate = onUpdate
        self.onPreview = onPreview
        self.onDelete = onDelete
        self.onDeleted = onDeleted
        self.onRestore = onRestore
        self.onLeave = onLeave
        self.onRemove = onRemove
        self.onTransfer = onTransfer
    }

    var calls: Log { log.withLock { $0 } }

    func updatePlan(id: String, _ body: UpdatePlanBody) async throws(APIError) -> PlanDetail {
        log.withLock { $0.updates.append(body) }
        return try await onUpdate(body)
    }

    func deletionPreview(planId: String) async throws(APIError) -> DeletionPreview {
        try await onPreview()
    }

    func deletePlan(id: String, confirmTitle: String) async throws(APIError) -> DeletionResult {
        log.withLock { $0.confirmTitles.append(confirmTitle) }
        return try await onDelete(confirmTitle)
    }

    func deletedPlans() async throws(APIError) -> [DeletedPlan] {
        try await onDeleted()
    }

    func restorePlan(id: String) async throws(APIError) -> PlanDetail {
        log.withLock { $0.restores.append(id) }
        return try await onRestore(id)
    }

    func leavePlan(id: String) async throws(APIError) {
        log.withLock { $0.leaves += 1 }
        try await onLeave(id)
    }

    func removeMember(planId: String, userId: String) async throws(APIError) {
        log.withLock { $0.removals.append(userId) }
        try await onRemove(userId)
    }

    func transferOwnership(planId: String, newOwnerId: String) async throws(APIError) {
        log.withLock { $0.transfers.append(newOwnerId) }
        try await onTransfer(newOwnerId)
    }

    func addGuest(planId: String, displayName: String) async throws(APIError) -> PlanMember {
        log.withLock { $0.guestsAdded.append(displayName) }
        return try await onAddGuest(displayName)
    }

    func renameGuest(planId: String, guestId: String, displayName: String) async throws(APIError) -> PlanMember {
        log.withLock { $0.guestRenames.append("\(guestId)=\(displayName)") }
        return try await onRenameGuest(displayName)
    }

    func removeGuest(planId: String, guestId: String) async throws(APIError) {
        log.withLock { $0.guestRemovals.append(guestId) }
        try await onRemoveGuest(guestId)
    }

    /// The fixture guest (Carla, added by Anna) under another name.
    static func guest(named name: String) -> PlanMember {
        let base = PlanFixtures.guest
        return PlanMember(
            user: UserSummary(id: base.id, displayName: name, isGuest: true), role: .member, status: .active,
            joinedAt: base.joinedAt, leftAt: nil, addedBy: base.addedBy)
    }
}
