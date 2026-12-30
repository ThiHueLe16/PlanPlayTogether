/// Body of `POST /plans/{planId}/transfer-ownership`.
struct TransferOwnershipBody: Encodable, Hashable, Sendable {
    let newOwnerId: String
}
