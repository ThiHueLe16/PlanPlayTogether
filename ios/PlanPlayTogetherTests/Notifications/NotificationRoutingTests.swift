import Testing
@testable import PlanPlayTogether

@MainActor
struct NotificationRoutingTests {
    @Test func aTappedNotificationIsTakenOnce() {
        let router = NotificationRouter()
        let target = NotificationTarget(planId: "p-1", kind: .chat)
        router.open(target)

        #expect(router.take() == target)
        #expect(router.take() == nil)
    }

    @Test func onlyTheChatOnScreenHidesItsBanners() {
        let chat = ChatOnScreen()
        let message = NotificationTarget(planId: "p-1", kind: .chat)
        #expect(!chat.covers(message))

        chat.shows(planId: "p-1")
        #expect(chat.covers(message))
        #expect(!chat.covers(NotificationTarget(planId: "p-2", kind: .chat)), "another plan's chat")
        #expect(!chat.covers(NotificationTarget(planId: "p-1", kind: .expense, id: "e")), "not a message")

        chat.hides(planId: "p-1")
        #expect(!chat.covers(message))
    }

    @Test func aChatOpenedOverAnotherKeepsItsClaim() {
        let chat = ChatOnScreen()
        chat.shows(planId: "p-1")
        chat.shows(planId: "p-2")
        chat.hides(planId: "p-1")   // the first one goes away after the second appeared

        #expect(chat.covers(NotificationTarget(planId: "p-2", kind: .chat)))
    }
}
