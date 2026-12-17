import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct MagicLinkViewModelTests {
    @Test func aValidLinkSignsIn() async {
        let repository = MockAuthRepository()
        let signedIn = SignInRecorder()
        let viewModel = MagicLinkViewModel(repository: repository, onSignedIn: { signedIn.record($0) })

        await viewModel.open(token: "link-1")

        #expect(repository.calls.links == ["link-1"])
        #expect(signedIn.results == [MockAuthRepository.result])
        #expect(viewModel.state == .idle)
    }

    @Test func anUsedLinkExplainsAndCanBeDismissed() async {
        let repository = MockAuthRepository(onLink: { _ throws(APIError) in throw ServerErrors.make(.otpExpired, status: 410) })
        let signedIn = SignInRecorder()
        let viewModel = MagicLinkViewModel(repository: repository, onSignedIn: { signedIn.record($0) })

        await viewModel.open(token: "link-1")

        guard case .failed = viewModel.state else { Issue.record("expected a failure"); return }
        #expect(signedIn.results.isEmpty)
        viewModel.dismiss()
        #expect(viewModel.state == .idle)
    }

    @Test func aSecondOpenWhileVerifyingIsIgnored() async {
        let gate = Gate()
        let repository = MockAuthRepository(onLink: { _ throws(APIError) in
            await gate.pass()
            return MockAuthRepository.result
        })
        let viewModel = MagicLinkViewModel(repository: repository, onSignedIn: { _ in })

        let first = Task { await viewModel.open(token: "link-1") }
        await gate.waitUntilReached()
        await viewModel.open(token: "link-1")
        gate.open()
        await first.value

        #expect(repository.calls.links.count == 1)
    }

    @Test func aChangedSessionIsNotShownAsAFailure() async {
        let repository = MockAuthRepository(onLink: { _ throws(APIError) in throw .cancelled })
        let viewModel = MagicLinkViewModel(repository: repository, onSignedIn: { _ in })

        await viewModel.open(token: "link-1")

        #expect(viewModel.state == .idle)
    }
}
