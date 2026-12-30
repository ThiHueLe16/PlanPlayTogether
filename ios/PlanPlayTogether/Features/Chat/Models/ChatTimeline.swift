/// The messages loaded so far, oldest first, without duplicates (a resend is broadcast again; REST and the socket
/// may both deliver a message), plus the cursor for older ones.
struct ChatTimeline: Hashable, Sendable {
    private(set) var messages: [ChatMessage] = []
    /// Where the next older page starts; `nil` once the beginning of the chat is loaded.
    private(set) var olderCursor: String?

    init() {}

    /// The newest page, replacing everything loaded before.
    init(newest page: CursorPage<ChatMessage>) {
        messages = page.items.reversed()
        messages.sort { $0.isBefore($1) }
        olderCursor = page.nextCursor
    }

    var hasOlder: Bool { olderCursor != nil }
    var newest: ChatMessage? { messages.last }
    var isEmpty: Bool { messages.isEmpty }

    func contains(clientMsgId: String) -> Bool {
        messages.contains { $0.answers(clientMsgId: clientMsgId) }
    }

    /// Adds a message (or replaces the copy with the same id, e.g. with a fresher image URL).
    /// - Returns: whether it was new.
    @discardableResult
    mutating func insert(_ message: ChatMessage) -> Bool {
        if let index = messages.firstIndex(where: { $0.id == message.id }) {
            messages[index] = message
            return false
        }
        // Almost always the newest: look for its place from the end.
        var index = messages.endIndex
        while index > messages.startIndex, message.isBefore(messages[index - 1]) {
            index -= 1
        }
        messages.insert(message, at: index)
        return true
    }

    /// The newest page again (after a reconnect): merged when it reaches `anchorId` (the newest message shown
    /// when it was asked for); when it doesn't (more was missed than one page holds) it replaces the timeline, so
    /// no gap is ever shown as a continuous chat. Messages that arrived live meanwhile don't count as reaching.
    /// - Returns: whether anything new arrived.
    @discardableResult
    mutating func merge(newest page: CursorPage<ChatMessage>, anchorId: String?) -> Bool {
        let reachesLoaded = anchorId.map { anchor in page.items.contains { $0.id == anchor } } ?? true
        if !messages.isEmpty, !reachesLoaded, page.hasMore {
            self = ChatTimeline(newest: page)
            return true
        }
        if messages.isEmpty {
            olderCursor = page.nextCursor
        }
        var anyNew = false
        for message in page.items where insert(message) {
            anyNew = true
        }
        return anyNew
    }

    /// The page before the oldest loaded message.
    mutating func appendOlder(_ page: CursorPage<ChatMessage>) {
        for message in page.items {
            insert(message)
        }
        olderCursor = page.nextCursor
    }
}
