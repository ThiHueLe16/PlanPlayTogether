/// `POST /plans/{planId}/guests` and `PATCH /plans/{planId}/guests/{guestId}` (contract §6 "Guests").
struct GuestNameBody: Encodable, Hashable, Sendable {
    let displayName: String
}
