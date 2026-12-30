import Foundation
import Testing
@testable import PlanPlayTogether

struct InviteReferenceTests {
    private static let token = "Abc_def-0123456789xyzQRS"

    @Test(arguments: ["K7Q2M9XD", "k7q2m9xd", " K7Q2-M9XD ", "k7q2 m9xd"])
    func readsJoinCodesLeniently(_ text: String) {
        let reference = InviteReference(text: text)
        #expect(reference?.value == "K7Q2M9XD")
        #expect(reference?.isJoinCode == true)
    }

    @Test(arguments: ["K7Q2M9X", "K7Q2M9XDA", "K7Q2M9X0", "K7Q2M9XO", "K7Q2M9X1", "K7Q2M9XI", "K7Q2M9X!", ""])
    func refusesCodesOutsideTheAlphabet(_ text: String) {
        #expect(InviteReference(text: text) == nil)
    }

    @Test(arguments: ["https://ppt.app/i/\(token)", "ppt://i/\(token)", "HTTPS://PPT.APP/i/\(token)?utm=chat"])
    func readsTheTokenFromInviteLinks(_ link: String) throws {
        let reference = try #require(InviteReference(url: URL(string: link)!))
        #expect(reference.value == Self.token)
        #expect(!reference.isJoinCode)
        // A pasted link works the same.
        #expect(InviteReference(text: "  \(link)\n") == reference)
    }

    @Test(arguments: ["http://ppt.app/i/\(token)", "https://evil.app/i/\(token)", "https://ppt.app/x/\(token)",
                      "https://ppt.app/i/\(token)/more", "https://ppt.app/i/short", "https://ppt.app/i/has%20space0123456789",
                      "ppt://auth/verify?token=\(token)"])
    func ignoresOtherLinks(_ link: String) {
        #expect(InviteReference(url: URL(string: link)!) == nil)
    }

    @Test func neverPrintsTheToken() throws {
        let reference = try #require(InviteReference(url: URL(string: "https://ppt.app/i/\(Self.token)")!))
        #expect(!String(describing: reference).contains(Self.token))
        #expect(!String(describing: MockInvitesRepository.created).contains("secret-token"))
    }
}
