/// For SwiftUI previews and sample data: the fixture plan's payments; every action answers at once.
struct PreviewSettlementsRepository: SettlementsRepository {
    var page = SettlementFixtures.page

    func pairwise(planId: String, userId: String) async throws(APIError) -> PairwiseBalance {
        userId.lowercased() == SettlementFixtures.maya.id.lowercased() ? SettlementFixtures.withMaya : SettlementFixtures.withBen
    }

    func settlements(planId: String, status: SettlementStatus?, page request: PageRequest) async throws(APIError) -> CursorPage<Settlement> {
        guard let status else { return page }
        return CursorPage(items: page.items.filter { $0.status == status }, nextCursor: nil)
    }

    func create(planId: String, _ body: CreateSettlementBody, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement {
        Settlement(
            id: "s-new", from: SettlementFixtures.anna, to: SettlementFixtures.maya, amount: body.amount,
            proofUrl: SettlementFixtures.proofUrl, note: body.note, status: .pendingConfirmation,
            createdAt: SettlementFixtures.pendingFromBen.createdAt)
    }

    func confirm(id: String, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement {
        decided(id, as: .confirmed)
    }

    func reject(id: String, reason: String, idempotencyKey: IdempotencyKey) async throws(APIError) -> Settlement {
        decided(id, as: .rejected, reason: reason)
    }

    func cancel(id: String) async throws(APIError) -> Settlement {
        decided(id, as: .cancelled)
    }

    private func decided(_ id: String, as status: SettlementStatus, reason: String? = nil) -> Settlement {
        let base = page.items.first { $0.id == id } ?? SettlementFixtures.pendingFromBen
        return Settlement(
            id: base.id, from: base.from, to: base.to, amount: base.amount, proofUrl: base.proofUrl, note: base.note,
            status: status, rejectReason: reason, createdAt: base.createdAt, decidedAt: base.createdAt,
            version: base.version + 1)
    }
}
