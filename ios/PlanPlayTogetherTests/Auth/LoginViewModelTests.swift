import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct LoginViewModelTests {
    @Test func sendsTheNormalizedIdentifierAndMovesOnToTheCode() async throws {
        let repository = MockAuthRepository()
        let clock = TestClock()
        let viewModel = LoginViewModel(repository: repository, now: { clock.now })
        viewModel.identifier = " Anna@Mail.com "

        #expect(viewModel.canSend)
        await viewModel.sendCode()

        #expect(repository.calls.requested.map(\.value) == ["anna@mail.com"])
        let pending = try #require(viewModel.pendingSignIn)
        #expect(pending.challenge == MockAuthRepository.challenge)
        #expect(pending.sentAt == clock.now)
        #expect(viewModel.problem == nil)
        #expect(!viewModel.isSending)
    }

    @Test func anInvalidIdentifierNeverReachesTheServer() async {
        let repository = MockAuthRepository()
        let viewModel = LoginViewModel(repository: repository)
        viewModel.identifier = "anna@"

        #expect(!viewModel.canSend)
        await viewModel.sendCode()

        #expect(repository.calls.requested.isEmpty)
        #expect(viewModel.problem != nil)
        viewModel.identifier = "anna@m"
        #expect(viewModel.problem == nil)
    }

    @Test func whenTextMessagesAreOffItSuggestsEmail() async {
        let repository = MockAuthRepository(onRequest: { _ throws(APIError) in throw ServerErrors.invalidField("channel") })
        let viewModel = LoginViewModel(repository: repository)
        viewModel.channel = .sms
        viewModel.identifier = "+49 151 1234 5678"

        await viewModel.sendCode()

        #expect(viewModel.problem?.suggestsEmail == true)
        #expect(viewModel.pendingSignIn == nil)
        viewModel.useEmailInstead()
        #expect(viewModel.channel == .email)
        #expect(viewModel.identifier.isEmpty)
        #expect(viewModel.problem == nil)
    }

    @Test func aFailingSmsProviderAlsoSuggestsEmail() async {
        let repository = MockAuthRepository(onRequest: { _ throws(APIError) in
            throw ServerErrors.make(.smsUnavailable, status: 503, retryAfter: 30)
        })
        let viewModel = LoginViewModel(repository: repository)
        viewModel.channel = .sms
        viewModel.identifier = "+4915112345678"

        await viewModel.sendCode()

        #expect(viewModel.problem?.suggestsEmail == true)
    }

    @Test func aNumberTheProviderRefusesSuggestsEmail() async {
        let repository = MockAuthRepository(onRequest: { _ throws(APIError) in throw ServerErrors.invalidField("identifier") })
        let viewModel = LoginViewModel(repository: repository)
        viewModel.channel = .sms
        viewModel.identifier = "+4915112345678"

        await viewModel.sendCode()

        #expect(viewModel.problem?.suggestsEmail == true)
    }

    @Test func tooManyCodesSaysHowLongToWait() async throws {
        let repository = MockAuthRepository(onRequest: { _ throws(APIError) in
            throw ServerErrors.make(.rateLimited, status: 429, retryAfter: 600)
        })
        let viewModel = LoginViewModel(repository: repository)
        viewModel.identifier = "anna@mail.com"

        await viewModel.sendCode()

        let problem = try #require(viewModel.problem)
        #expect(problem.message.contains(WaitTime.text(seconds: 600)))
        #expect(!problem.suggestsEmail)
    }

    @Test func offlineShowsTheGeneralMessage() async {
        let repository = MockAuthRepository(onRequest: { _ throws(APIError) in throw .transport(.notConnectedToInternet) })
        let viewModel = LoginViewModel(repository: repository)
        viewModel.identifier = "anna@mail.com"

        await viewModel.sendCode()

        #expect(viewModel.problem?.message == ErrorPresentation(APIError.transport(.notConnectedToInternet))?.message)
    }

    @Test func aSecondTapWhileSendingSendsNothing() async {
        let gate = Gate()
        let repository = MockAuthRepository(onRequest: { _ throws(APIError) in
            await gate.pass()
            return MockAuthRepository.challenge
        })
        let viewModel = LoginViewModel(repository: repository)
        viewModel.identifier = "anna@mail.com"

        let first = Task { await viewModel.sendCode() }
        await gate.waitUntilReached()
        #expect(viewModel.isSending)
        #expect(!viewModel.canSend)
        await viewModel.sendCode()
        gate.open()
        await first.value

        #expect(repository.calls.requested.count == 1)
    }
}
