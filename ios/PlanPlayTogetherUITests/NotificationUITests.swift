import XCTest

/// A tapped notification opens its screen, and the notification settings (sample data: notifications allowed).
/// `-open-notification planId:KIND[:id]` stands in for the tap: real pushes need APNs.
@MainActor
final class NotificationUITests: XCTestCase {
    private let app = XCUIApplication()

    private func launch(openingNotification target: String? = nil) {
        continueAfterFailure = false
        app.launchArguments = ["-sample-data"] + (target.map { ["-open-notification", $0] } ?? [])
        app.launch()
    }

    func testAChatNotificationOpensThePlansChat() {
        launch(openingNotification: "p-lisbon:CHAT")

        expectScreen("Chat")
        goBack(to: "Lisbon long weekend")
        goBack(to: "Plans")
    }

    func testAPaymentNotificationOpensThePayments() {
        launch(openingNotification: "p-lisbon:SETTLEMENT:s-1")

        expectScreen("Payments")
        goBack(to: "Lisbon long weekend")
    }

    func testAnExpenseNotificationOpensTheExpense() {
        launch(openingNotification: "p-lisbon:EXPENSE:e-dinner")

        expectScreen("Dinner at Ramiro")
        goBack(to: "Lisbon long weekend")
    }

    func testAPlanCanBeMutedInItsSettings() {
        launch(openingNotification: "p-lisbon:PLAN")
        expectScreen("Lisbon long weekend")

        let settings = app.buttons["Plan settings"]
        if !settings.waitForExistence(timeout: 2) {
            let bar = app.navigationBars["Lisbon long weekend"]
            bar.buttons.element(boundBy: bar.buttons.count - 1).tap()
        }
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        expectScreen("Plan settings")

        let mute = app.switches["mute-plan"]
        for _ in 0..<5 where !mute.exists { app.swipeUp() }
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        XCTAssertEqual(mute.value as? String, "0")
        mute.switches.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No notifications from this plan. Its news still shows in the app."]
            .waitForExistence(timeout: 5))
        XCTAssertEqual(mute.value as? String, "1")
    }

    func testCreatingAPlanExplainsNotificationsBeforeIOSAsks() {
        continueAfterFailure = false
        // Not asked yet; the argument domain hides a "shown" flag left by an earlier run.
        app.launchArguments = ["-sample-data", "-notifications-not-determined", "-notifications.prePromptShown", "NO"]
        app.launch()
        expectScreen("Plans")

        app.buttons["Add"].tap()
        let newPlan = app.buttons["New plan"]
        XCTAssertTrue(newPlan.waitForExistence(timeout: 5))
        newPlan.tap()
        let title = app.textFields["Title, e.g. Lisbon long weekend"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Lisbon long weekend")
        app.buttons["Create"].tap()

        XCTAssertTrue(app.staticTexts["Stay in the loop"].waitForExistence(timeout: 10), "the pre-prompt")
        XCTAssertTrue(app.buttons["Turn on notifications"].exists)
        app.buttons["Not now"].tap()
        XCTAssertFalse(app.staticTexts["Stay in the loop"].waitForExistence(timeout: 2))
        expectScreen("Lisbon long weekend")
    }

    func testTheAccountMenuShowsTheNotificationSettings() {
        launch()
        expectScreen("Plans")

        app.buttons["Account"].tap()
        let item = app.buttons["Notifications"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()

        expectScreen("Notifications")
        let status = app.descendants(matching: .any)["notification-status"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        let allowedText = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "You get a notification"))
        XCTAssertTrue(allowedText.firstMatch.waitForExistence(timeout: 5), "notifications are on")
        XCTAssertFalse(app.buttons["Open Settings"].exists)
        app.buttons["Done"].tap()
        expectScreen("Plans")
    }

    private func expectScreen(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            app.navigationBars[title].waitForExistence(timeout: 5),
            "expected the \"\(title)\" screen; on screen: \(app.navigationBars.allElementsBoundByIndex.map(\.identifier))",
            file: file, line: line)
    }

    private func goBack(to title: String, file: StaticString = #filePath, line: UInt = #line) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        expectScreen(title, file: file, line: line)
    }
}
