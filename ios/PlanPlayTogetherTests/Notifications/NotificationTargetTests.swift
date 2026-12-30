import Foundation
import Testing
@testable import PlanPlayTogether

struct NotificationTargetTests {
    @Test func readsThePlanAndTarget() {
        let target = NotificationTarget(userInfo: [
            "aps": ["alert": ["title": "Lisbon", "body": "Anna: hi"]],
            "planId": "p-1", "target": ["type": "EXPENSE", "id": "e-1"],
        ])
        #expect(target == NotificationTarget(planId: "p-1", kind: .expense, id: "e-1"))
    }

    @Test func aChatTargetNeedsNoId() {
        let target = NotificationTarget(userInfo: ["planId": "p-1", "target": ["type": "CHAT"]])
        #expect(target == NotificationTarget(planId: "p-1", kind: .chat))
    }

    @Test func anUnknownOrMissingTargetOpensThePlan() {
        #expect(NotificationTarget(userInfo: ["planId": "p-1", "target": ["type": "POLL", "id": "x"]])
            == NotificationTarget(planId: "p-1", kind: .plan, id: "x"))
        #expect(NotificationTarget(userInfo: ["planId": "p-1"]) == NotificationTarget(planId: "p-1", kind: .plan))
    }

    @Test func anEventOrExpenseWithoutItsIdOpensThePlan() {
        #expect(NotificationTarget(userInfo: ["planId": "p-1", "target": ["type": "EVENT"]])
            == NotificationTarget(planId: "p-1", kind: .plan))
        #expect(NotificationTarget(userInfo: ["planId": "p-1", "target": ["type": "EXPENSE", "id": ""]])
            == NotificationTarget(planId: "p-1", kind: .plan))
    }

    @Test func notOneOfOurs() {
        #expect(NotificationTarget(userInfo: [:]) == nil)
        #expect(NotificationTarget(userInfo: ["planId": ""]) == nil)
        #expect(NotificationTarget(userInfo: ["planId": 42]) == nil)
    }

    @Test func theLaunchArgumentOfUITests() {
        #expect(NotificationTarget(launchArgument: "p-lisbon:CHAT") == NotificationTarget(planId: "p-lisbon", kind: .chat))
        #expect(NotificationTarget(launchArgument: "p-lisbon:EVENT:ev-1")
            == NotificationTarget(planId: "p-lisbon", kind: .event, id: "ev-1"))
        #expect(NotificationTarget(launchArgument: "p-lisbon") == nil)
        #expect(NotificationTarget(launchArgument: ":CHAT") == nil)
        #expect(NotificationTarget(launchArgument: "p-lisbon:chat") == nil)
    }

    @Test func theDeviceTokenIsLowerCaseHex() {
        #expect(DeviceToken.hex(Data([0x00, 0x0F, 0xA0, 0xFF])) == "000fa0ff")
    }
}
