import Foundation
import Testing
@testable import PlanPlayTogether

struct TokenStoreTests {
    private let tokens = AuthTokens(
        accessToken: "secret-access", refreshToken: "secret-refresh",
        accessTokenExpiresAt: Date(timeIntervalSince1970: 1_800_000_000))

    @Test func keychainStoreSavesReplacesAndClears() throws {
        let store = KeychainTokenStore(service: "com.planplaytogether.tests.\(UUID().uuidString)")
        defer { try? store.clear() }

        #expect(try store.load() == nil)
        try store.save(tokens)
        #expect(try store.load() == tokens)

        let rotated = AuthTokens(
            accessToken: "a2", refreshToken: "r2", accessTokenExpiresAt: tokens.accessTokenExpiresAt)
        try store.save(rotated)
        #expect(try store.load() == rotated)

        try store.clear()
        #expect(try store.load() == nil)
        try store.clear()
    }

    @Test func tokensNeverAppearInDescriptions() {
        for text in [String(describing: tokens), String(reflecting: tokens), "\(tokens)"] {
            #expect(!text.contains("secret"))
        }
    }

    @Test func expiryCountsFromWhenTheAnswerArrived() {
        let received = Date(timeIntervalSince1970: 1_000)
        let made = AuthTokens(accessToken: "a", refreshToken: "r", expiresIn: 900, receivedAt: received)
        #expect(made.accessTokenExpiresAt == Date(timeIntervalSince1970: 1_900))
    }
}
