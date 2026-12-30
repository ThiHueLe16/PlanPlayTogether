import Foundation

/// One row of the chat as shown: a day heading, a message (mine or someone's), a SYSTEM line, or one of my
/// messages still being sent.
enum ChatRow: Identifiable, Hashable, Sendable {
    /// The start of a day (local midnight).
    case day(Date)
    /// `showsSender`: the first of a run of messages by the same person (name and avatar shown).
    case message(ChatMessage, isMine: Bool, showsSender: Bool)
    case system(ChatMessage)
    case outgoing(OutgoingMessage)

    var id: String {
        switch self {
        case .day(let date): "day-\(date.timeIntervalSinceReferenceDate)"
        case .message(let message, _, _), .system(let message): message.id
        case .outgoing(let message): "out-\(message.clientMsgId)"
        }
    }

    var isDay: Bool {
        if case .day = self { return true }
        return false
    }

    /// The rows for `messages` (oldest first), then my unconfirmed ones.
    static func rows(
        messages: [ChatMessage], outgoing: [OutgoingMessage], myId: String?, calendar: Calendar = .current
    ) -> [ChatRow] {
        var rows: [ChatRow] = []
        var currentDay: Date?
        var previousSender: String?
        for message in messages {
            let day = calendar.startOfDay(for: message.createdAt)
            if day != currentDay {
                rows.append(.day(day))
                currentDay = day
                previousSender = nil
            }
            if message.isSystem {
                rows.append(.system(message))
                previousSender = nil
                continue
            }
            let senderId = message.sender?.id
            let isMine = myId != nil && senderId == myId
            rows.append(.message(message, isMine: isMine, showsSender: !isMine && senderId != previousSender))
            previousSender = senderId
        }
        rows.append(contentsOf: outgoing.map(ChatRow.outgoing))
        return rows
    }
}
