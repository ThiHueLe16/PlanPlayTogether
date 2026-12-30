import Foundation

/// Turns an `Endpoint` into a `URLRequest`: URL, JSON body and the contract's headers.
struct RequestFactory: Sendable {
    let baseURL: URL
    var timeout: TimeInterval = 30

    func request<Response>(for endpoint: Endpoint<Response>, accessToken: String?) throws(APIError) -> URLRequest {
        guard var components = URLComponents(url: url(for: endpoint.path), resolvingAgainstBaseURL: false) else {
            throw .invalidRequest("Invalid path '\(endpoint.path)'.")
        }
        if !endpoint.query.isEmpty {
            components.queryItems = endpoint.query
        }
        guard let url = components.url else {
            throw .invalidRequest("Invalid path '\(endpoint.path)'.")
        }

        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = endpoint.method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = endpoint.body {
            do {
                request.httpBody = try JSONCoding.encoder().encode(body)
            } catch {
                throw .invalidRequest("Could not encode the request body: \(error)")
            }
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        if let key = endpoint.idempotencyKey {
            request.setValue(key.value, forHTTPHeaderField: "Idempotency-Key")
        }
        return request
    }

    private func url(for path: String) -> URL {
        let relative = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return baseURL.appending(path: relative, directoryHint: .notDirectory)
    }
}
