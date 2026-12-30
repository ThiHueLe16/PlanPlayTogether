/// `POST /plans/{planId}/settlements` (contract §8): I paid `toUserId` this amount; the proof is a READY `PROOF`
/// upload of mine. `note` is left out when blank.
struct CreateSettlementBody: Encodable, Hashable, Sendable {
    let toUserId: String
    let amount: Money
    let proofMediaId: String
    let note: String?
}
