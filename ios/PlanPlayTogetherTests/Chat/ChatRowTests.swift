import Foundation
import Testing
@testable import PlanPlayTogether

struct ChatRowTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func kinds(_ rows: [ChatRow]) -> [String] {
        rows.map { row in
            switch row {
            case .day: "day"
            case .message(let message, let isMine, let showsSender):
                "\(message.id)\(isMine ? " mine" : "")\(showsSender ? " +sender" : "")"
            case .system(let message): "system \(message.id)"
            case .outgoing(let message): "out \(message.clientMsgId)"
            }
        }
    }

    @Test func groupsByDayAndShowsTheSenderOncePerRun() {
        let rows = ChatRow.rows(
            messages: ChatFixtures.messages, outgoing: [], myId: ChatFixtures.anna.id, calendar: utc)

        #expect(kinds(rows) == [
            "day", "m-01 +sender", "m-02 mine", "system m-03", "m-04 +sender", "m-05",
            "day", "system m-06",
        ])
    }

    @Test func theSenderIsShownAgainAfterMyMessageOrANewDay() {
        let messages = [
            ChatTestData.text("m-1", by: ChatFixtures.ben, minute: 0),
            ChatTestData.text("m-2", by: ChatFixtures.anna, minute: 1),
            ChatTestData.text("m-3", by: ChatFixtures.ben, minute: 2),
            ChatTestData.text("m-4", by: ChatFixtures.ben, minute: 24 * 60),
        ]

        let rows = ChatRow.rows(messages: messages, outgoing: [], myId: "u-anna", calendar: utc)

        #expect(kinds(rows) == ["day", "m-1 +sender", "m-2 mine", "m-3 +sender", "day", "m-4 +sender"])
    }

    @Test func withoutKnowingWhoIAmNothingIsMine() {
        let rows = ChatRow.rows(messages: [ChatFixtures.reply], outgoing: [], myId: nil, calendar: utc)

        #expect(kinds(rows) == ["day", "m-02 +sender"])
    }

    @Test func unconfirmedMessagesComeLast() {
        let pending = OutgoingMessage(clientMsgId: "c-new", content: .text("Hi"))

        let rows = ChatRow.rows(messages: [ChatFixtures.hello], outgoing: [pending], myId: "u-anna", calendar: utc)

        #expect(kinds(rows) == ["day", "m-01 +sender", "out c-new"])
        #expect(Set(rows.map(\.id)).count == rows.count)
    }
}
