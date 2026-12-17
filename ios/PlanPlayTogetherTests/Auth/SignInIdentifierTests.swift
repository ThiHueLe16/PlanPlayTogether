import Testing
@testable import PlanPlayTogether

/// Mirrors the backend `IdentifierNormalizer`.
struct SignInIdentifierTests {
    @Test func emailIsTrimmedAndLowerCased() {
        #expect(SignInIdentifier("  Anna.Schmidt+trips@Mail.COM \n", channel: .email)?.value == "anna.schmidt+trips@mail.com")
    }

    @Test(arguments: [
        "", "anna", "anna@", "@mail.com", "anna@mail", "anna@mail.c", ".anna@mail.com", "anna.@mail.com",
        "an..na@mail.com", "anna@@mail.com", "anna smith@mail.com", "\"anna\"@mail.com", "anna@mail.com,bob@mail.com",
        "anna@-mail.com", "anna@mail.com\nbob",
    ])
    func refusesWhatTheServerRefuses(_ email: String) {
        #expect(SignInIdentifier(email, channel: .email) == nil)
    }

    @Test func phoneLosesItsSeparators() {
        #expect(SignInIdentifier(" +49 (151) 1234-5678 ", channel: .sms)?.value == "+4915112345678")
        #expect(SignInIdentifier("+44.20.7946.0958", channel: .sms)?.value == "+442079460958")
    }

    @Test(arguments: ["015112345678", "+0151123456", "+12345", "+1234567890123456", "+49 151 abc", "+49/151/12345678"])
    func refusesNumbersThatAreNotE164(_ phone: String) {
        #expect(SignInIdentifier(phone, channel: .sms) == nil)
    }

    @Test func masksForDisplayAndRedactsDescriptions() throws {
        let email = try #require(SignInIdentifier("anna@mail.com", channel: .email))
        #expect(email.masked == "a•••@mail.com")
        #expect(!String(describing: email).contains("anna"))
        let phone = try #require(SignInIdentifier("+4915112345678", channel: .sms))
        #expect(phone.masked == "•••• 5678")
        #expect(!String(describing: OtpRequestBody(phone)).contains("5678"))
    }
}
