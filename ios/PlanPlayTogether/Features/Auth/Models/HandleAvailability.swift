/// `GET /users/handle-availability`: the normalized handle and whether it is free (advisory).
struct HandleAvailability: Decodable, Hashable, Sendable {
    let handle: String
    let available: Bool
}
