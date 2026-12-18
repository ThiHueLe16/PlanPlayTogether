import XCTest

/// Taps through the plan screens on sample data (`-sample-data`: no server, signed in as Anna) and checks that
/// every link opens the right screen, and that Back returns to where it came from.
@MainActor
final class PlanNavigationUITests: XCTestCase {
    private let app = XCUIApplication()

    private func launch() {
        continueAfterFailure = false
        app.launchArguments = ["-sample-data"]
        app.launch()
    }

    // MARK: Itinerary

    func testEachEventOpensItsOwnScreen() {
        launch()
        openItinerary()

        tapText("Tram 28 to Alfama")
        expectScreen("Tram 28 to Alfama")
        goBack(to: "Itinerary")

        tapText("Dinner at Cervejaria Ramiro")
        expectScreen("Dinner at Cervejaria Ramiro")
        XCTAssertTrue(app.staticTexts["Spent at this event"].waitForExistence(timeout: 5))
        goBack(to: "Itinerary")

        tapText("Day trip to Sintra")
        expectScreen("Dinner at Cervejaria Ramiro")   // the sample data answers every other event with the dinner
        goBack(to: "Itinerary")
    }

    func testAnEventsTotalOpensItsExpensesAndEachExpenseOpens() {
        launch()
        openItinerary()

        let total = app.buttons["event-row-expenses"].firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        total.tap()
        expectScreen("Dinner at Cervejaria Ramiro")
        XCTAssertTrue(app.staticTexts["Newest first"].waitForExistence(timeout: 5), "the event's expense list")

        tapText("Ramen")
        expectScreen("Ramen")
        goBack(to: "Dinner at Cervejaria Ramiro")

        tapText("Dinner at Ramiro")
        expectScreen("Dinner at Ramiro")
        goBack(to: "Dinner at Cervejaria Ramiro")
        goBack(to: "Itinerary")
    }

    func testTheEventScreensTotalOpensItsExpenses() {
        launch()
        openItinerary()
        tapText("Dinner at Cervejaria Ramiro")
        expectScreen("Dinner at Cervejaria Ramiro")

        let spent = app.buttons["event-expenses"]
        XCTAssertTrue(spent.waitForExistence(timeout: 5))
        spent.tap()
        XCTAssertTrue(app.staticTexts["Newest first"].waitForExistence(timeout: 5), "the event's expense list")

        tapText("Ramen")
        expectScreen("Ramen")
        goBack(to: "Dinner at Cervejaria Ramiro")
    }

    // MARK: Chat

    func testAChatLineOpensItsExpense() {
        launch()
        openPlan()
        tapText("Chat")
        expectScreen("Chat")

        let line = app.buttons["system-line-m-06"]
        XCTAssertTrue(line.waitForExistence(timeout: 5), "the expense line is a link")
        line.tap()
        expectScreen("Dinner at Ramiro")
        goBack(to: "Chat")
        // The chat is still there, with its messages.
        XCTAssertTrue(app.buttons["system-line-m-06"].waitForExistence(timeout: 5))
    }

    // MARK: Expenses

    func testThePlansExpensesOpenOneByOne() {
        launch()
        openPlan()
        tapText("Expenses")
        expectScreen("Expenses")

        tapText("Ramen")
        expectScreen("Ramen")
        goBack(to: "Expenses")

        tapText("Dinner at Ramiro")
        expectScreen("Dinner at Ramiro")
        goBack(to: "Expenses")
        goBack(to: "Lisbon long weekend")
    }

    // MARK: Settings

    func testSettingsAndDeletePlanOpen() {
        launch()
        openPlan()

        let settings = app.buttons["Plan settings"]
        if !settings.waitForExistence(timeout: 2) {
            // The toolbar may put it in its overflow menu.
            app.navigationBars["Lisbon long weekend"].buttons.element(boundBy: app.navigationBars["Lisbon long weekend"].buttons.count - 1).tap()
        }
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        expectScreen("Plan settings")

        tapText("Delete plan")
        expectScreen("Delete plan")
        goBack(to: "Plan settings")
        goBack(to: "Lisbon long weekend")
    }

    // MARK: Steps

    private func openPlan() {
        tapText("Lisbon long weekend")
        expectScreen("Lisbon long weekend")
    }

    private func openItinerary() {
        openPlan()
        tapText("Itinerary")
        expectScreen("Itinerary")
    }

    private func tapText(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        // Any element: a row that is itself a button exposes its texts as buttons.
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", text)).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\"\(text)\" not on screen", file: file, line: line)
        element.tap()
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
