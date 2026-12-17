import Foundation
import os
@testable import PlanPlayTogether

final class MockInvitesRepository: InvitesRepository {
    typealias CreateHandler = @Sendable (InviteDuration, Int?) async throws(APIError) -> CreatedInvite
    typealias ListHandler = @Sendable () async throws(APIError) -> [InviteSummary]
    typealias RevokeHandler = @Sendable (String) async throws(APIError) -> Void
    typealias PreviewHandler = @Sendable (InviteReference) async throws(APIError) -> InvitePreview
    typealias AcceptHandler = @Sendable (InviteReference) async throws(APIError) -> PlanDetail

    static let created = CreatedInvite(
        inviteId: "i-new", url: URL(string: "https://ppt.app/i/secret-token-0123456789")!, joinCode: "H3JK9WQE",
        expiresAt: Date(timeIntervalSince1970: 1_800_259_200), maxUses: nil)

    struct Log: Sendable {
        var created: [(duration: InviteDuration, maxUses: Int?)] = []
        var revoked: [String] = []
        var previews: [InviteReference] = []
        var accepts: [InviteReference] = []
    }

    private let onCreate: CreateHandler
    private let onList: ListHandler
    private let onRevoke: RevokeHandler
    private let onPreview: PreviewHandler
    private let onAccept: AcceptHandler
    private let log = OSAllocatedUnfairLock(initialState: Log())

    init(
        onCreate: @escaping CreateHandler = { _, _ throws(APIError) in MockInvitesRepository.created },
        onList: @escaping ListHandler = { () throws(APIError) in PlanFixtures.invites },
        onRevoke: @escaping RevokeHandler = { _ throws(APIError) in },
        onPreview: @escaping PreviewHandler = { _ throws(APIError) in PlanFixtures.invitePreview },
        onAccept: @escaping AcceptHandler = { _ throws(APIError) in PlanFixtures.lisbonDetail }
    ) {
        self.onCreate = onCreate
        self.onList = onList
        self.onRevoke = onRevoke
        self.onPreview = onPreview
        self.onAccept = onAccept
    }

    var calls: Log { log.withLock { $0 } }

    func createInvite(planId: String, duration: InviteDuration, maxUses: Int?) async throws(APIError) -> CreatedInvite {
        log.withLock { $0.created.append((duration, maxUses)) }
        return try await onCreate(duration, maxUses)
    }

    func invites(planId: String) async throws(APIError) -> [InviteSummary] {
        try await onList()
    }

    func revokeInvite(planId: String, inviteId: String) async throws(APIError) {
        log.withLock { $0.revoked.append(inviteId) }
        try await onRevoke(inviteId)
    }

    func preview(_ reference: InviteReference) async throws(APIError) -> InvitePreview {
        log.withLock { $0.previews.append(reference) }
        return try await onPreview(reference)
    }

    func accept(_ reference: InviteReference) async throws(APIError) -> PlanDetail {
        log.withLock { $0.accepts.append(reference) }
        return try await onAccept(reference)
    }
}
