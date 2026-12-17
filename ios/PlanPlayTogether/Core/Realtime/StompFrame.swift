import Foundation

/// A STOMP 1.2 frame: command, ordered headers and a raw body.
struct StompFrame: Hashable, Sendable {
    let command: String
    let headers: [StompHeader]
    let body: Data

    init(_ command: String, headers: [StompHeader] = [], body: Data = Data()) {
        self.command = command
        self.headers = headers
        self.body = body
    }

    /// The first header with this name (STOMP 1.2 §"Repeated Header Entries").
    subscript(header name: String) -> String? {
        headers.first { $0.name == name }?.value
    }
}
