import Foundation
import Testing
@testable import PlanPlayTogether

struct DesignSystemTests {
    @Test(arguments: [(2_200, BalanceTone.owedToMe), (-1, .iOwe), (0, .settled)] as [(Int64, BalanceTone)])
    func balanceToneFollowsTheSignOfNet(amountMinor: Int64, expected: BalanceTone) {
        #expect(BalanceTone(Money(amountMinor: amountMinor, currency: "EUR")) == expected)
    }

    @Test func offlineErrorsOfferRetry() throws {
        let presentation = try #require(ErrorPresentation(APIError.transport(.notConnectedToInternet)))
        #expect(presentation.title == "You're offline")
        #expect(presentation.canRetry)
    }

    @Test func serverErrorsShowTheServerMessageAndRetryOnlyWhenItHelps() throws {
        let conflict = APIServerError(
            status: 409, code: .versionConflict, message: "Someone else changed this expense.",
            details: nil, traceId: nil, retryAfterSeconds: nil)
        let presentation = try #require(ErrorPresentation(APIError.server(conflict)))
        #expect(presentation.message == "Someone else changed this expense.")
        #expect(!presentation.canRetry)

        let busy = APIServerError(
            status: 503, code: .smsUnavailable, message: "Try again", details: nil, traceId: nil,
            retryAfterSeconds: 30)
        #expect(ErrorPresentation(APIError.server(busy))?.canRetry == true)
    }

    @Test func cancellationIsNotShown() {
        #expect(ErrorPresentation(APIError.cancelled) == nil)
        #expect(ErrorPresentation(CancellationError()) == nil)
    }

    @Test func serverFaultsCarryTheTraceIdAndTooManyOtpAttemptsNeedANewCode() {
        let fault = APIServerError(
            status: 500, code: .internalError, message: "Unexpected", details: nil, traceId: "4bf9",
            retryAfterSeconds: nil)
        #expect(ErrorPresentation(APIError.server(fault))?.message.contains("4bf9") == true)

        let attempts = APIServerError(
            status: 429, code: .otpTooManyAttempts, message: "Too many", details: nil, traceId: nil,
            retryAfterSeconds: 0)
        #expect(!APIError.server(attempts).isRetryable)
        #expect(!APIError.unexpectedStatus(404, traceId: nil).isRetryable)
    }

    @Test func asyncStateExposesItsValue() {
        #expect(AsyncState<Int>.loaded(3).value == 3)
        #expect(AsyncState<Int>.loading.value == nil)
        #expect(AsyncState<Int>.loading.isLoading)
    }
}
