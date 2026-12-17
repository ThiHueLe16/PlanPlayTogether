import Foundation
import Testing
@testable import PlanPlayTogether

struct MagicLinkTests {
    @Test(arguments: ["https://ppt.app/auth/verify?token=abc123", "ppt://auth/verify?token=abc123",
                      "HTTPS://PPT.APP/auth/verify?token=abc123&utm=mail"])
    func readsTheTokenFromSignInLinks(_ link: String) {
        #expect(MagicLink.token(from: URL(string: link)!) == "abc123")
    }

    @Test(arguments: ["http://ppt.app/auth/verify?token=abc", "https://evil.app/auth/verify?token=abc",
                      "https://ppt.app/invite/abc?token=abc", "ppt://auth/verify", "ppt://auth/verify?token=",
                      "ppt://plans/verify?token=abc"])
    func ignoresOtherLinks(_ link: String) {
        #expect(MagicLink.token(from: URL(string: link)!) == nil)
    }

    @Test func refusesOverlongTokens() {
        let link = "ppt://auth/verify?token=" + String(repeating: "a", count: 201)
        #expect(MagicLink.token(from: URL(string: link)!) == nil)
    }
}
