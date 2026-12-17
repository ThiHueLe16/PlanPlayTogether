import Foundation
import os
@testable import PlanPlayTogether

/// An `HTTPTransport` that answers from a closure and records every request it was given.
final class ScriptedTransport: HTTPTransport {
    typealias Handler = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    private let handler: Handler
    private let log = OSAllocatedUnfairLock<[URLRequest]>(initialState: [])

    init(_ handler: @escaping Handler) {
        self.handler = handler
    }

    var requests: [URLRequest] { log.withLock { $0 } }

    func requests(to path: String) -> [URLRequest] {
        requests.filter { $0.url?.path().hasSuffix(path) == true }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        log.withLock { $0.append(request) }
        return try await handler(request)
    }

    static func reply(
        _ status: Int, _ body: String = "", headers: [String: String] = [:], for request: URLRequest
    ) -> (Data, HTTPURLResponse) {
        let response = HTTPURLResponse(
            url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: headers.merging(["Content-Type": "application/json"]) { mine, _ in mine })!
        return (Data(body.utf8), response)
    }

    static func errorBody(_ code: String, message: String = "nope") -> String {
        #"{"code":"\#(code)","message":"\#(message)","traceId":"t-1"}"#
    }
}
