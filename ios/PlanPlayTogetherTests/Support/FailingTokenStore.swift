import os
@testable import PlanPlayTogether

/// An in-memory `TokenStore` whose reads or writes can be made to fail, like a locked Keychain.
final class FailingTokenStore: TokenStore {
    struct Locked: Error {}

    private struct State {
        var tokens: AuthTokens?
        var failLoad = false
        var failSave = false
    }

    private let state: OSAllocatedUnfairLock<State>

    init(_ tokens: AuthTokens? = nil, failLoad: Bool = false, failSave: Bool = false) {
        state = OSAllocatedUnfairLock(initialState: State(tokens: tokens, failLoad: failLoad, failSave: failSave))
    }

    var stored: AuthTokens? { state.withLock { $0.tokens } }

    func setFailures(load: Bool, save: Bool) {
        state.withLock {
            $0.failLoad = load
            $0.failSave = save
        }
    }

    func load() throws -> AuthTokens? {
        try state.withLock { state in
            if state.failLoad { throw Locked() }
            return state.tokens
        }
    }

    func save(_ tokens: AuthTokens) throws {
        try state.withLock { state in
            if state.failSave { throw Locked() }
            state.tokens = tokens
        }
    }

    func clear() {
        state.withLock { $0.tokens = nil }
    }
}
