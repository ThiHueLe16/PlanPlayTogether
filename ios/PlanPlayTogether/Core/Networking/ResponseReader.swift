import Foundation

/// Turns an HTTP answer into the endpoint's response type, or into an `APIError` built from the error envelope.
struct ResponseReader: Sendable {
    private struct Envelope: Decodable {
        let code: APIErrorCode
        let message: String
        let details: JSONValue?
        let traceId: String?
    }

    func read<Response: Decodable & Sendable>(
        _ type: Response.Type, data: Data, response: HTTPURLResponse
    ) throws(APIError) -> Response {
        guard (200..<300).contains(response.statusCode) else {
            throw error(data: data, response: response)
        }
        if let empty = EmptyResponse() as? Response {
            return empty
        }
        // `204 No Content` for an optional answer (e.g. no suggested rate) reads as `nil`.
        if data.isEmpty, let optional = Response.self as? any AbsentBodyRepresentable.Type,
           let absent = optional.absent as? Response {
            return absent
        }
        do {
            return try JSONCoding.decoder().decode(Response.self, from: data)
        } catch {
            throw .decoding("\(Response.self): \(error)")
        }
    }

    func error(data: Data, response: HTTPURLResponse) -> APIError {
        let headerTraceId = response.value(forHTTPHeaderField: "X-Trace-Id")
        guard let server = serverError(
            envelope: data, status: response.statusCode, fallbackTraceId: headerTraceId,
            retryAfterSeconds: RetryAfter.seconds(from: response.value(forHTTPHeaderField: "Retry-After")))
        else {
            return .unexpectedStatus(response.statusCode, traceId: headerTraceId)
        }
        return .server(server)
    }

    /// The error envelope in `data`, or `nil` if it is not one. Also used for STOMP ERROR frame bodies.
    func serverError(
        envelope data: Data, status: Int, fallbackTraceId: String? = nil, retryAfterSeconds: Int? = nil
    ) -> APIServerError? {
        guard let envelope = try? JSONCoding.decoder().decode(Envelope.self, from: data) else { return nil }
        return APIServerError(
            status: status,
            code: envelope.code,
            message: envelope.message,
            details: envelope.details,
            traceId: envelope.traceId ?? fallbackTraceId,
            retryAfterSeconds: retryAfterSeconds)
    }
}
