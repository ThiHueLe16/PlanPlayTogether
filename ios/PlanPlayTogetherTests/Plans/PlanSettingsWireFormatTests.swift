import Foundation
import Testing
@testable import PlanPlayTogether

/// The plan-settings calls against contract §6.
struct PlanSettingsWireFormatTests {
    private static let baseURL = URL(string: "http://localhost:8080/api/v1")!
    private static let tokens = AuthTokens(accessToken: "a", refreshToken: "r", accessTokenExpiresAt: .distantFuture)
    private static let user = #"{"id":"u-1","handle":"anna_s","displayName":"Anna","isFormerMember":false}"#
    private static let detail = #"{"id":"p-1","title":"Lisbon","startDate":"2026-12-12","endDate":"2026-12-13","currency":"EUR","memberAvatars":[],"memberCount":1,"unreadCount":0,"unread":{"chat":0,"itinerary":0,"expenses":0},"myNetBalance":{"amountMinor":0,"currency":"EUR"},"days":["2026-12-12","2026-12-13"],"myRole":"OWNER","createdBy":\#(user),"version":4}"#

    private func repository(_ transport: ScriptedTransport) -> LivePlanSettingsRepository {
        let session = AuthSession(store: InMemoryTokenStore(Self.tokens), baseURL: Self.baseURL, transport: transport)
        return LivePlanSettingsRepository(api: APIClient(baseURL: Self.baseURL, transport: transport, session: session))
    }

    private static func json(_ request: URLRequest) -> [String: Any]? {
        request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    @Test func aPatchSendsTheVersionAndOnlyWhatChangedWithNullForCleared() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(200, Self.detail, for: $0) }
        var body = UpdatePlanBody(version: 3)
        body.title = .set("Lisbon")
        body.destination = .clear
        body.endDate = .set(CalendarDate("2026-12-13")!)
        body.coverMediaId = .clear

        let plan = try await repository(transport).updatePlan(id: "p-1", body)

        #expect(plan.version == 4)
        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "PATCH")
        #expect(request.url?.path() == "/api/v1/plans/p-1")
        let sent = String(decoding: try #require(request.httpBody), as: UTF8.self)
        #expect(sent == #"{"coverMediaId":null,"destination":null,"endDate":"2026-12-13","title":"Lisbon","version":3}"#)
    }

    @Test func theOtherCallsUseTheContractsPathsAndBodies() async throws {
        let transport = ScriptedTransport { request in
            switch (request.httpMethod!, request.url!.path()) {
            case ("GET", "/api/v1/plans/p-1/deletion-preview"):
                ScriptedTransport.reply(200, #"{"eventCount":2,"photoCount":0,"expenseCount":1,"messageCount":9,"openBalances":[{"from":{"id":"u-2","isFormerMember":true},"to":\#(Self.user),"amount":{"amountMinor":1250,"currency":"EUR"}}]}"#, for: request)
            case ("DELETE", "/api/v1/plans/p-1"):
                ScriptedTransport.reply(200, #"{"deletedAt":"2026-12-17T10:00:00Z","purgeAfter":"2027-01-16T10:00:00Z"}"#, for: request)
            case ("GET", "/api/v1/plans/deleted"):
                ScriptedTransport.reply(200, #"[{"id":"p-1","title":"Lisbon","deletedAt":"2026-12-17T10:00:00Z","purgeAfter":"2027-01-16T10:00:00Z"}]"#, for: request)
            case ("POST", "/api/v1/plans/p-1/restore"):
                ScriptedTransport.reply(200, Self.detail, for: request)
            default:
                ScriptedTransport.reply(204, for: request)
            }
        }
        let repository = repository(transport)

        let preview = try await repository.deletionPreview(planId: "p-1")
        let deletion = try await repository.deletePlan(id: "p-1", confirmTitle: "Lisbon")
        let deleted = try await repository.deletedPlans()
        let restored = try await repository.restorePlan(id: "p-1")
        try await repository.leavePlan(id: "p-1")
        try await repository.removeMember(planId: "p-1", userId: "u-2")
        try await repository.transferOwnership(planId: "p-1", newOwnerId: "u-3")

        #expect(preview.openBalances.first?.from.isFormerMember == true)
        #expect(preview.openBalances.first?.amount == Money(amountMinor: 1250, currency: "EUR"))
        #expect(deletion.purgeAfter.timeIntervalSince(deletion.deletedAt) == 30 * 86_400)
        #expect(deleted.map(\.id) == ["p-1"])
        #expect(restored.version == 4)
        let requests = transport.requests
        #expect(requests.map { "\($0.httpMethod!) \($0.url!.path())" } == [
            "GET /api/v1/plans/p-1/deletion-preview",
            "DELETE /api/v1/plans/p-1",
            "GET /api/v1/plans/deleted",
            "POST /api/v1/plans/p-1/restore",
            "POST /api/v1/plans/p-1/leave",
            "DELETE /api/v1/plans/p-1/members/u-2",
            "POST /api/v1/plans/p-1/transfer-ownership",
        ])
        #expect(Self.json(requests[1]) as? [String: String] == ["confirmTitle": "Lisbon"])
        #expect(Self.json(requests[6]) as? [String: String] == ["newOwnerId": "u-3"])
    }

    @Test func readsTheBalancesThatBlockLeaving() async throws {
        let transport = ScriptedTransport { request in
            ScriptedTransport.reply(409, #"{"code":"MEMBER_HAS_OPEN_BALANCE","message":"Settle first.","details":{"balances":[{"with":\#(Self.user),"net":{"amountMinor":-1450,"currency":"EUR"}},{"with":{"id":"u-2","isFormerMember":false},"net":{"amountMinor":0,"currency":"EUR"},"pendingSettlementId":"s-1"}]},"traceId":"t-1"}"#, for: request)
        }

        let error = await #expect(throws: APIError.self) { try await repository(transport).leavePlan(id: "p-1") }

        let blocks = MemberBalanceBlock.blocks(in: try #require(error))
        #expect(blocks.map(\.with.id) == ["u-1", "u-2"])
        #expect(blocks[0].net == Money(amountMinor: -1450, currency: "EUR"))
        #expect(blocks[0].pendingSettlementId == nil)
        #expect(blocks[1].pendingSettlementId == "s-1")
    }

    @Test func unreadableBlocksAreNoneRatherThanACrash() {
        #expect(MemberBalanceBlock.blocks(in: ServerErrors.make(.memberHasOpenBalance, status: 409)).isEmpty)
        let odd = ServerErrors.make(.memberHasOpenBalance, status: 409, details: .object(["balances": .string("?")]))
        #expect(MemberBalanceBlock.blocks(in: odd).isEmpty)
    }
}
