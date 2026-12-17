import Foundation
import os
@testable import PlanPlayTogether

final class MockProfileSetupRepository: ProfileSetupRepository {
    typealias LoadHandler = @Sendable () async throws(APIError) -> UserProfile
    typealias CheckHandler = @Sendable (String) async throws(APIError) -> HandleAvailability
    typealias NamesHandler = @Sendable (_ handle: String, _ displayName: String) async throws(APIError) -> UserProfile
    typealias AvatarHandler = @Sendable (_ mediaId: String) async throws(APIError) -> UserProfile

    static let incomplete = UserProfile(id: "u-1", email: "anna@mail.com", profileComplete: false)
    static let complete = UserProfile(id: "u-1", handle: "anna_s", displayName: "Anna", profileComplete: true)

    private let onLoad: LoadHandler
    private let onCheck: CheckHandler
    private let onNames: NamesHandler
    private let onAvatar: AvatarHandler
    private let log = OSAllocatedUnfairLock(initialState: Log())

    struct Log: Sendable {
        var loads = 0
        var checked: [String] = []
        var names: [(handle: String, displayName: String)] = []
        var avatars: [String] = []
    }

    init(
        onLoad: @escaping LoadHandler = { () throws(APIError) in MockProfileSetupRepository.incomplete },
        onCheck: @escaping CheckHandler = { handle throws(APIError) in HandleAvailability(handle: handle, available: true) },
        onNames: @escaping NamesHandler = { _, _ throws(APIError) in MockProfileSetupRepository.complete },
        onAvatar: @escaping AvatarHandler = { _ throws(APIError) in MockProfileSetupRepository.complete }
    ) {
        self.onLoad = onLoad
        self.onCheck = onCheck
        self.onNames = onNames
        self.onAvatar = onAvatar
    }

    var calls: Log { log.withLock { $0 } }

    func loadProfile() async throws(APIError) -> UserProfile {
        log.withLock { $0.loads += 1 }
        return try await onLoad()
    }

    func checkHandle(_ handle: String) async throws(APIError) -> HandleAvailability {
        log.withLock { $0.checked.append(handle) }
        return try await onCheck(handle)
    }

    func saveNames(handle: String, displayName: String) async throws(APIError) -> UserProfile {
        log.withLock { $0.names.append((handle, displayName)) }
        return try await onNames(handle, displayName)
    }

    func setAvatar(mediaId: String) async throws(APIError) -> UserProfile {
        log.withLock { $0.avatars.append(mediaId) }
        return try await onAvatar(mediaId)
    }
}
