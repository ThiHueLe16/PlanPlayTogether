import Foundation
import os
@testable import PlanPlayTogether

/// Answers from closures and records what it was asked.
final class MockAuthRepository: AuthRepository {
    typealias RequestHandler = @Sendable (SignInIdentifier) async throws(APIError) -> OtpChallenge
    typealias VerifyHandler = @Sendable (_ code: String, _ challengeId: String) async throws(APIError) -> SignInResult
    typealias LinkHandler = @Sendable (_ token: String) async throws(APIError) -> SignInResult

    static let challenge = OtpChallenge(challengeId: "c-1", expiresAt: Date(timeIntervalSince1970: 1_800_000_600))
    static let result = SignInResult(
        tokens: AuthTokens(accessToken: "access-1", refreshToken: "refresh-1", accessTokenExpiresAt: .distantFuture),
        profile: UserProfile(id: "u-1", profileComplete: false), isNewUser: true)

    private let onRequest: RequestHandler
    private let onVerify: VerifyHandler
    private let onLink: LinkHandler
    private let log = OSAllocatedUnfairLock(initialState: Log())

    struct Log: Sendable {
        var requested: [SignInIdentifier] = []
        var verified: [(code: String, challengeId: String)] = []
        var links: [String] = []
        var loggedOut: [String] = []
    }

    init(
        onRequest: @escaping RequestHandler = { _ throws(APIError) in MockAuthRepository.challenge },
        onVerify: @escaping VerifyHandler = { _, _ throws(APIError) in MockAuthRepository.result },
        onLink: @escaping LinkHandler = { _ throws(APIError) in MockAuthRepository.result }
    ) {
        self.onRequest = onRequest
        self.onVerify = onVerify
        self.onLink = onLink
    }

    var calls: Log { log.withLock { $0 } }

    func requestCode(_ identifier: SignInIdentifier) async throws(APIError) -> OtpChallenge {
        log.withLock { $0.requested.append(identifier) }
        return try await onRequest(identifier)
    }

    func verifyCode(_ code: String, challengeId: String) async throws(APIError) -> SignInResult {
        log.withLock { $0.verified.append((code, challengeId)) }
        return try await onVerify(code, challengeId)
    }

    func verifyMagicLink(token: String) async throws(APIError) -> SignInResult {
        log.withLock { $0.links.append(token) }
        return try await onLink(token)
    }

    func logout(refreshToken: String) async {
        log.withLock { $0.loggedOut.append(refreshToken) }
    }
}
