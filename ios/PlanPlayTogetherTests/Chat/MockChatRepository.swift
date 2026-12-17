import Foundation
import os
@testable import PlanPlayTogether

/// Answers with the fixture chat unless a handler says otherwise; records what was asked and sent.
final class MockChatRepository: ChatRepository {
    typealias MessagesHandler = @Sendable (PageRequest) async throws(APIError) -> CursorPage<ChatMessage>
    typealias SendHandler = @Sendable (SendMessageBody) async throws(APIError) -> ChatMessage
    typealias ReadHandler = @Sendable (String) async throws(APIError) -> Void

    struct Log: Sendable {
        var pages: [PageRequest] = []
        var sent: [SendMessageBody] = []
        var read: [String] = []
    }

    private let onMessages: MessagesHandler
    private let onSend: SendHandler
    private let onRead: ReadHandler
    private let log = OSAllocatedUnfairLock(initialState: Log())

    init(
        onMessages: @escaping MessagesHandler = { _ throws(APIError) in ChatFixtures.newestPage },
        onSend: @escaping SendHandler = { body throws(APIError) in ChatTestData.answer(to: body) },
        onRead: @escaping ReadHandler = { _ throws(APIError) in }
    ) {
        self.onMessages = onMessages
        self.onSend = onSend
        self.onRead = onRead
    }

    var calls: Log { log.withLock { $0 } }

    func messages(planId: String, page: PageRequest) async throws(APIError) -> CursorPage<ChatMessage> {
        log.withLock { $0.pages.append(page) }
        return try await onMessages(page)
    }

    func send(planId: String, _ body: SendMessageBody) async throws(APIError) -> ChatMessage {
        log.withLock { $0.sent.append(body) }
        return try await onSend(body)
    }

    func markRead(planId: String, messageId: String) async throws(APIError) {
        log.withLock { $0.read.append(messageId) }
        try await onRead(messageId)
    }
}
