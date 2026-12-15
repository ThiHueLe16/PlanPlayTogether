import Foundation

/// Environment-specific settings, read from Info.plist keys that are filled from Config/*.xcconfig.
struct AppConfig: Sendable, Equatable {
    let apiBaseURL: URL
    let webSocketURL: URL

    enum LoadError: Error, Equatable {
        case missingKey(String)
        case invalidURL(key: String, value: String)
    }

    init(apiBaseURL: URL, webSocketURL: URL) {
        self.apiBaseURL = apiBaseURL
        self.webSocketURL = webSocketURL
    }

    init(bundle: Bundle) throws {
        try self.init(infoDictionary: bundle.infoDictionary ?? [:])
    }

    init(infoDictionary: [String: Any]) throws {
        apiBaseURL = try Self.url(for: "APIBaseURL", in: infoDictionary, allowedSchemes: ["http", "https"])
        webSocketURL = try Self.url(for: "WebSocketURL", in: infoDictionary, allowedSchemes: ["ws", "wss"])
    }

    private static func url(for key: String, in info: [String: Any], allowedSchemes: Set<String>) throws -> URL {
        guard let value = info[key] as? String, !value.isEmpty else {
            throw LoadError.missingKey(key)
        }
        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(), allowedSchemes.contains(scheme),
              url.host() != nil else {
            throw LoadError.invalidURL(key: key, value: value)
        }
        return url
    }
}
