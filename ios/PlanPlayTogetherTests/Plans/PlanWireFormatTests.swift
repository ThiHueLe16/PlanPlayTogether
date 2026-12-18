import Foundation
import Testing
@testable import PlanPlayTogether

/// The plan and invite calls against contract §6.
struct PlanWireFormatTests {
    private static let baseURL = URL(string: "http://localhost:8080/api/v1")!
    private static let tokens = AuthTokens(accessToken: "a", refreshToken: "r", accessTokenExpiresAt: .distantFuture)
    private static let user = #"{"id":"u-1","handle":"anna_s","displayName":"Anna","isFormerMember":false}"#
    private static let summary = #"{"id":"p-1","title":"Lisbon","startDate":"2026-12-12","endDate":"2026-12-14","currency":"EUR","memberAvatars":[\#(user),{"id":"u-2","isFormerMember":false}],"memberCount":5,"unreadCount":3,"unread":{"chat":1,"itinerary":2,"expenses":0},"myNetBalance":{"amountMinor":-1450,"currency":"EUR"}}"#
    private static let detail = #"{"id":"p-1","title":"Lisbon","description":"Trams","startDate":"2026-12-12","endDate":"2026-12-13","currency":"EUR","memberAvatars":[],"memberCount":1,"unreadCount":0,"unread":{"chat":0,"itinerary":0,"expenses":0},"myNetBalance":{"amountMinor":0,"currency":"EUR"},"days":["2026-12-12","2026-12-13"],"myRole":"OWNER","createdBy":\#(user),"version":3}"#

    private func api(_ transport: ScriptedTransport) -> APIClient {
        let session = AuthSession(store: InMemoryTokenStore(Self.tokens), baseURL: Self.baseURL, transport: transport)
        return APIClient(baseURL: Self.baseURL, transport: transport, session: session)
    }

    private static func json(_ request: URLRequest) -> [String: Any]? {
        request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    @Test func markingASectionSeenIsAnEmptyPut() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(204, "", for: $0) }

        try await LivePlansRepository(api: api(transport)).markSeen(planId: "p-1", section: .itinerary)

        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "PUT")
        #expect(request.url?.path().hasSuffix("/plans/p-1/seen/itinerary") == true)
        #expect(request.httpBody == nil || request.httpBody?.isEmpty == true)
    }

    @Test func decodesAPageOfSummariesWithOmittedFields() async throws {
        let transport = ScriptedTransport {
            ScriptedTransport.reply(200, #"{"items":[\#(Self.summary)],"nextCursor":"c2"}"#, for: $0)
        }

        let page = try await LivePlansRepository(api: api(transport)).plans(PageRequest(cursor: "c1"))

        let plan = try #require(page.items.first)
        #expect(plan.destination == nil)
        #expect(plan.coverUrl == nil)
        #expect(plan.myNetBalance == Money(amountMinor: -1450, currency: "EUR"))
        #expect(plan.unread == PlanUnread(chat: 1, itinerary: 2, expenses: 0))
        #expect(plan.memberAvatars[1].name == "New member")
        #expect(page.nextCursor == "c2")
        #expect(transport.requests.first?.url?.query() == "cursor=c1&limit=30")
    }

    @Test func createsAPlanWithOnlyTheGivenFields() async throws {
        let transport = ScriptedTransport { ScriptedTransport.reply(201, Self.detail, for: $0) }
        var draft = PlanDraft(startDate: CalendarDate("2026-12-12")!, endDate: CalendarDate("2026-12-13")!, currency: "EUR")
        draft.title = "Lisbon"

        let plan = try await LivePlansRepository(api: api(transport))
            .createPlan(try #require(draft.body()), idempotencyKey: IdempotencyKey("key-1"))

        #expect(plan.myRole == .owner)
        #expect(plan.days.count == 2)
        #expect(plan.summary.id == "p-1")
        #expect(transport.requests.first?.value(forHTTPHeaderField: "Idempotency-Key") == "key-1")
        let body = try #require(transport.requests.first.flatMap(Self.json))
        #expect(Set(body.keys) == ["title", "startDate", "endDate", "currency"])
        #expect(body["startDate"] as? String == "2026-12-12")
    }

    @Test func decodesMembersInvitesAndAPreviewWithoutInviter() throws {
        let decoder = JSONCoding.decoder()
        let members = try decoder.decode([PlanMember].self, from: Data(#"[{"user":\#(Self.user),"role":"OWNER","status":"ACTIVE","joinedAt":"2026-12-01T10:00:00Z"}]"#.utf8))
        #expect(members.first?.leftAt == nil)
        #expect(members.first?.role == .owner)

        let invites = try decoder.decode([InviteSummary].self, from: Data(#"[{"inviteId":"i-1","joinCode":"K7Q2M9XD","expiresAt":"2026-12-15T10:00:00.123Z","useCount":2,"maxUses":5}]"#.utf8))
        #expect(invites.first?.maxUses == 5)

        let created = try decoder.decode(CreatedInvite.self, from: Data(#"{"inviteId":"i-1","url":"https://ppt.app/i/tok","joinCode":"K7Q2M9XD","expiresAt":"2026-12-15T10:00:00Z","maxUses":3}"#.utf8))
        #expect(created.maxUses == 3)

        let preview = try decoder.decode(InvitePreview.self, from: Data(#"{"planId":"p-1","planTitle":"Lisbon","startDate":"2026-12-12","endDate":"2026-12-13","memberCount":2,"alreadyMember":true}"#.utf8))
        #expect(preview.inviter == nil)
        #expect(preview.alreadyMember)
    }

    @Test func invitesUseTheContractsPaths() async throws {
        let transport = ScriptedTransport { request in
            let path = request.url!.path()
            if path.hasSuffix("/accept") { return ScriptedTransport.reply(200, Self.detail, for: request) }
            if request.httpMethod == "DELETE" { return ScriptedTransport.reply(204, for: request) }
            if path.hasSuffix("/invites") && request.httpMethod == "POST" {
                return ScriptedTransport.reply(201, #"{"inviteId":"i-1","url":"https://ppt.app/i/tok","joinCode":"K7Q2M9XD","expiresAt":"2026-12-15T10:00:00Z"}"#, for: request)
            }
            return ScriptedTransport.reply(200, #"{"planId":"p-1","planTitle":"Lisbon","startDate":"2026-12-12","endDate":"2026-12-13","inviter":\#(Self.user),"memberCount":2,"alreadyMember":false}"#, for: request)
        }
        let repository = LiveInvitesRepository(api: api(transport))
        let code = try #require(InviteReference(text: "k7q2-m9xd"))

        let invite = try await repository.createInvite(planId: "p-1", duration: .oneWeek, maxUses: nil)
        try await repository.revokeInvite(planId: "p-1", inviteId: "i-1")
        let preview = try await repository.preview(code)
        _ = try await repository.accept(code)

        #expect(invite.maxUses == nil)
        #expect(preview.coverUrl == nil)
        let requests = transport.requests
        #expect(requests.map { "\($0.httpMethod!) \($0.url!.path())" } == [
            "POST /api/v1/plans/p-1/invites", "DELETE /api/v1/plans/p-1/invites/i-1",
            "GET /api/v1/invites/K7Q2M9XD", "POST /api/v1/invites/K7Q2M9XD/accept",
        ])
        #expect(Self.json(requests[0]).map { Set($0.keys) } == ["expiresInHours"])
        #expect(Self.json(requests[0])?["expiresInHours"] as? Int == 168)
    }
}
