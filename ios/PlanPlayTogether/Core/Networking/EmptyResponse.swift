/// The response type of endpoints that answer without a body (`204`, `202` without content).
struct EmptyResponse: Decodable, Hashable, Sendable {}
