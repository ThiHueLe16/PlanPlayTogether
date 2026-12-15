import Foundation
import Testing
@testable import PlanPlayTogether

struct AppConfigTests {

    @Test func readsURLsFromInfoDictionary() throws {
        let config = try AppConfig(infoDictionary: [
            "APIBaseURL": "http://localhost:8080/api/v1",
            "WebSocketURL": "ws://localhost:8080/ws",
        ])
        #expect(config.apiBaseURL.absoluteString == "http://localhost:8080/api/v1")
        #expect(config.webSocketURL.absoluteString == "ws://localhost:8080/ws")
    }

    @Test func missingKeyIsReported() {
        #expect(throws: AppConfig.LoadError.missingKey("APIBaseURL")) {
            try AppConfig(infoDictionary: ["WebSocketURL": "ws://localhost:8080/ws"])
        }
    }

    @Test func wrongSchemeIsRejected() {
        #expect(throws: AppConfig.LoadError.invalidURL(key: "WebSocketURL", value: "http://localhost:8080/ws")) {
            try AppConfig(infoDictionary: [
                "APIBaseURL": "http://localhost:8080/api/v1",
                "WebSocketURL": "http://localhost:8080/ws",
            ])
        }
    }

    /// Catches broken xcconfig values (e.g. a URL cut off by an unescaped "//" comment).
    @Test func mainBundleConfigurationIsValid() throws {
        let config = try AppConfig(bundle: .main)
        #expect(config.apiBaseURL.path().hasSuffix("/api/v1"))
    }
}
