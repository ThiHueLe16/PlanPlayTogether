/// One `name:value` header of a STOMP frame. Order matters: for a repeated name the first one counts.
struct StompHeader: Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let name: String
    let value: String

    init(_ name: String, _ value: String) {
        self.name = name
        self.value = value
    }

    /// `Authorization` (the bearer token in CONNECT) is never printed.
    var description: String {
        name.lowercased() == "authorization" ? "\(name):<redacted>" : "\(name):\(value)"
    }

    var debugDescription: String { description }
}
