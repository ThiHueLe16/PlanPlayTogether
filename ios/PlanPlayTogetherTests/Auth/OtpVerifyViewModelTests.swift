import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct OtpVerifyViewModelTests {
    private let clock = TestClock()

    private func makeViewModel(
        _ repository: MockAuthRepository, signedIn: SignInRecorder = SignInRecorder()
    ) -> OtpVerifyViewModel {
        let pending = PendingSignIn(
            identifier: SignInIdentifier("anna@mail.com", channel: .email)!,
            challenge: MockAuthRepository.challenge, sentAt: clock.now)
        let clock = clock
        return OtpVerifyViewModel(
            pending: pending, repository: repository, now: { clock.now },
            onSignedIn: { signedIn.record($0) })
    }

    @Test func aCompleteCodeIsVerifiedAtOnceAndSignsIn() async {
        let repository = MockAuthRepository()
        let signedIn = SignInRecorder()
        let viewModel = makeViewModel(repository, signedIn: signedIn)

        viewModel.code = "48190"
        await viewModel.codeChanged()
        #expect(repository.calls.verified.isEmpty)

        viewModel.code = "481902"
        await viewModel.codeChanged()

        #expect(repository.calls.verified.map(\.code) == ["481902"])
        #expect(repository.calls.verified.map(\.challengeId) == ["c-1"])
        #expect(signedIn.results == [MockAuthRepository.result])
    }

    @Test func keepsOnlySixDigits() {
        let viewModel = makeViewModel(MockAuthRepository())
        viewModel.code = " 48-19 02 77"
        #expect(viewModel.code == "481902")
        viewModel.code = "٤٨١٩٠٢" // Arabic-Indic digits are not the code
        #expect(viewModel.code.isEmpty)
    }

    @Test func aWrongCodeSaysHowManyTriesAreLeft() async throws {
        let repository = MockAuthRepository(onVerify: { _, _ throws(APIError) in
            throw ServerErrors.make(.otpInvalid, details: .object(["remainingAttempts": .number(3)]))
        })
        let signedIn = SignInRecorder()
        let viewModel = makeViewModel(repository, signedIn: signedIn)

        viewModel.code = "111111"
        await viewModel.verify()

        #expect(viewModel.code.isEmpty)
        #expect(!viewModel.needsNewCode)
        guard case .problem(let text)? = viewModel.message else { Issue.record("no problem shown"); return }
        #expect(text.contains("3"))
        #expect(signedIn.results.isEmpty)
    }

    @Test func theLastWrongCodeAsksForANewOne() async {
        let repository = MockAuthRepository(onVerify: { _, _ throws(APIError) in
            throw ServerErrors.make(.otpInvalid, details: .object(["remainingAttempts": .number(0)]))
        })
        let viewModel = makeViewModel(repository)

        viewModel.code = "111111"
        await viewModel.verify()
        viewModel.code = "222222"

        #expect(viewModel.needsNewCode)
        #expect(!viewModel.canVerify)
    }

    @Test func anExpiredCodeOffersANewOneRightAway() async {
        let repository = MockAuthRepository(onVerify: { _, _ throws(APIError) in
            throw ServerErrors.make(.otpExpired, status: 410)
        })
        let viewModel = makeViewModel(repository)
        #expect(!viewModel.canResend(at: clock.now))

        viewModel.code = "481902"
        await viewModel.verify()

        #expect(viewModel.needsNewCode)
        #expect(viewModel.canResend(at: clock.now))
    }

    @Test func tooManyAttemptsWaitsForTheServersRetryAfter() async {
        let repository = MockAuthRepository(onVerify: { _, _ throws(APIError) in
            throw ServerErrors.make(.otpTooManyAttempts, status: 429, retryAfter: 120)
        })
        let viewModel = makeViewModel(repository)

        viewModel.code = "481902"
        await viewModel.verify()

        #expect(viewModel.needsNewCode)
        #expect(viewModel.secondsUntilResend(at: clock.now) == 120)
        clock.advance(by: 120)
        #expect(viewModel.canResend(at: clock.now))
    }

    @Test func aNetworkFailureLetsTheSameCodeBeSentAgain() async {
        let repository = MockAuthRepository(onVerify: { _, _ throws(APIError) in throw .transport(.timedOut) })
        let viewModel = makeViewModel(repository)

        viewModel.code = "481902"
        await viewModel.verify()

        #expect(viewModel.code == "481902")
        #expect(viewModel.canVerify)
    }

    @Test func aWrongCodeIsNotSentTwice() async {
        // Each try costs one of the 5 attempts: re-typing a code the server already refused sends nothing.
        let repository = MockAuthRepository(onVerify: { _, _ throws(APIError) in
            throw ServerErrors.make(.otpInvalid)
        })
        let viewModel = makeViewModel(repository)

        viewModel.code = "111111"
        await viewModel.verify()
        viewModel.code = "111111"
        await viewModel.codeChanged()

        #expect(repository.calls.verified.count == 1)
    }

    @Test func aDoubleSubmitVerifiesOnce() async {
        let gate = Gate()
        let repository = MockAuthRepository(onVerify: { _, _ throws(APIError) in
            await gate.pass()
            return MockAuthRepository.result
        })
        let viewModel = makeViewModel(repository)
        viewModel.code = "481902"

        let first = Task { await viewModel.verify() }
        await gate.waitUntilReached()
        await viewModel.verify()
        await viewModel.codeChanged()
        gate.open()
        await first.value

        #expect(repository.calls.verified.count == 1)
    }

    @Test func resendWaitsForTheCooldownThenUsesTheNewChallenge() async {
        let repository = MockAuthRepository(onRequest: { _ throws(APIError) in
            OtpChallenge(challengeId: "c-2", expiresAt: .distantFuture)
        })
        let viewModel = makeViewModel(repository)

        await viewModel.resend()
        #expect(repository.calls.requested.isEmpty)
        #expect(viewModel.secondsUntilResend(at: clock.now) == 30)

        clock.advance(by: 30)
        await viewModel.resend()
        #expect(repository.calls.requested.map(\.value) == ["anna@mail.com"])
        #expect(viewModel.secondsUntilResend(at: clock.now) == 30)
        guard case .info? = viewModel.message else { Issue.record("no confirmation shown"); return }

        viewModel.code = "481902"
        await viewModel.verify()
        #expect(repository.calls.verified.map(\.challengeId) == ["c-2"])
    }

    @Test func aRateLimitedResendWaitsAsLongAsTheServerSays() async {
        let repository = MockAuthRepository(onRequest: { _ throws(APIError) in
            throw ServerErrors.make(.rateLimited, status: 429, retryAfter: 400)
        })
        let viewModel = makeViewModel(repository)
        clock.advance(by: 30)

        await viewModel.resend()

        #expect(viewModel.secondsUntilResend(at: clock.now) == 400)
    }

    @Test func aCodeTypedDuringAResendWaitsForTheNewChallenge() async {
        let gate = Gate()
        let repository = MockAuthRepository(onRequest: { _ throws(APIError) in
            await gate.pass()
            return OtpChallenge(challengeId: "c-2", expiresAt: .distantFuture)
        })
        let viewModel = makeViewModel(repository)
        clock.advance(by: 30)

        let resend = Task { await viewModel.resend() }
        await gate.waitUntilReached()
        viewModel.code = "481902"
        await viewModel.codeChanged()
        #expect(repository.calls.verified.isEmpty)
        gate.open()
        await resend.value

        #expect(viewModel.code.isEmpty) // the old code belongs to the closed challenge
    }

    @Test func anUnknownChallengeAsksForANewCode() async {
        let repository = MockAuthRepository(onVerify: { _, _ throws(APIError) in throw ServerErrors.make(.otpInvalid) })
        let viewModel = makeViewModel(repository)

        viewModel.code = "481902"
        await viewModel.verify()

        #expect(viewModel.needsNewCode)
        #expect(viewModel.canResend(at: clock.now))
    }

    @Test func theDayLongLockPointsToTheEmailLink() async {
        let repository = MockAuthRepository(onVerify: { _, _ throws(APIError) in
            throw ServerErrors.make(.otpTooManyAttempts, status: 429, retryAfter: 20 * 3600)
        })
        let viewModel = makeViewModel(repository)

        viewModel.code = "481902"
        await viewModel.verify()

        guard case .problem(let text)? = viewModel.message else { Issue.record("no problem shown"); return }
        #expect(text.contains("link"))
    }
}

/// Records sign-ins handed to the coordinator.
@MainActor
final class SignInRecorder {
    private(set) var results: [SignInResult] = []

    func record(_ result: SignInResult) {
        results.append(result)
    }
}
