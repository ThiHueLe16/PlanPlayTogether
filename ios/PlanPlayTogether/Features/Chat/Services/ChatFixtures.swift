import Foundation

/// Sample chat for previews and tests (Lisbon plan; Anna is "me").
enum ChatFixtures {
    static let anna = UserSummary(id: "u-anna", handle: "anna", displayName: "Anna Berg")
    static let ben = UserSummary(id: "u-ben", handle: "ben", displayName: "Ben Okafor")
    static let maya = UserSummary(id: "u-maya", handle: "maya", displayName: "Maya Lindqvist")

    static let context = PlanContext(
        planId: "0193a000-0000-7000-8000-000000000001", title: "Lisbon long weekend", currency: "EUR",
        startDate: CalendarDate(year: 2026, month: 12, day: 18)!, endDate: CalendarDate(year: 2026, month: 12, day: 21)!,
        days: [
            CalendarDate(year: 2026, month: 12, day: 18)!, CalendarDate(year: 2026, month: 12, day: 19)!,
            CalendarDate(year: 2026, month: 12, day: 20)!, CalendarDate(year: 2026, month: 12, day: 21)!,
        ],
        myRole: .member)

    /// 2026-12-16 18:00 UTC plus `minutes`.
    static func time(_ minutes: Int) -> Date {
        Date(timeIntervalSince1970: 1_797_444_000 + TimeInterval(minutes * 60))
    }

    static let hello = ChatMessage(
        id: "m-01", clientMsgId: "c-01", type: .text, sender: ben, body: "Who's up for the tram 28 on Friday?",
        createdAt: time(0))
    static let reply = ChatMessage(
        id: "m-02", clientMsgId: "c-02", type: .text, sender: anna, body: "Me! Early, before the queues 🚋",
        createdAt: time(3))
    static let joined = ChatMessage(
        id: "m-03", type: .system, body: "Maya Lindqvist joined the plan", ref: ChatRef(type: "MEMBER", id: maya.id),
        createdAt: time(10))
    static let photo = ChatMessage(
        id: "m-04", clientMsgId: "c-04", type: .image, sender: maya,
        imageUrl: URL(string: "https://example.com/preview.jpg"), createdAt: time(12))
    static let mayaText = ChatMessage(
        id: "m-05", clientMsgId: "c-05", type: .text, sender: maya, body: "This is the view from the flat.",
        createdAt: time(12))
    static let expense = ChatMessage(
        id: "m-06", type: .system, body: "Ben Okafor added “Dinner at Ramiro” (€84.00)",
        ref: ChatRef(type: "EXPENSE", id: "e-01"), createdAt: time(24 * 60 + 5))

    /// Oldest first.
    static let messages = [hello, reply, joined, photo, mayaText, expense]

    /// The newest page as the server sends it (newest first).
    static let newestPage = CursorPage(items: messages.reversed(), nextCursor: nil)
}
