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

    // MARK: Badges

    func testEachSectionShowsItsNewsUntilItIsOpened() {
        launch()
        openPlan()
        XCTAssertTrue(app.descendants(matching: .any)["unread-itinerary"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["unread-expenses"].exists)

        tapText("Itinerary")
        expectScreen("Itinerary")
        goBack(to: "Lisbon long weekend")

        XCTAssertTrue(app.descendants(matching: .any)["unread-expenses"].waitForExistence(timeout: 5),
                      "the other section's news stays")
        XCTAssertFalse(app.descendants(matching: .any)["unread-itinerary"].exists, "seen")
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

    // MARK: Balances and payments

    /// Sample data: I owe Maya; Ben owes me and sent a payment that waits for my confirmation.
    private let mayaId = "0193a000-0000-7000-8000-00000000000c"
    private let benId = "0193a000-0000-7000-8000-00000000000b"

    func testAMemberIOweOpensTheBalanceAndSettleUp() {
        launch()
        openBalances()

        let maya = app.buttons["member-balance-\(mayaId)"]
        XCTAssertTrue(maya.waitForExistence(timeout: 5), "a member row is a link")
        maya.tap()
        expectScreen("Maya Lindqvist")
        XCTAssertTrue(app.staticTexts["What makes up this balance"].waitForExistence(timeout: 5))

        let settleUp = app.buttons["settle-up"]
        XCTAssertTrue(settleUp.waitForExistence(timeout: 5), "I owe Maya, so I can settle up")
        settleUp.tap()
        expectScreen("Pay Maya Lindqvist")
        XCTAssertTrue(app.textFields["settle-up-amount"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()   // nothing changed: closes without asking
        expectScreen("Maya Lindqvist")

        // A confirmed payment is a line of the balance, and opens its detail.
        let paid = app.buttons["pair-payment-s-confirmed"]
        XCTAssertTrue(paid.waitForExistence(timeout: 5), "a payment line is a link")
        paid.tap()
        expectScreen("Payment")
        XCTAssertTrue(app.staticTexts["Coffee"].waitForExistence(timeout: 5), "its note")
        app.buttons["Done"].tap()
        expectScreen("Maya Lindqvist")

        goBack(to: "Balances")
    }

    func testAPendingPaymentOpensFromTheMembersBalance() {
        launch()
        openBalances()

        let ben = app.buttons["member-balance-\(benId)"]
        XCTAssertTrue(ben.waitForExistence(timeout: 5))
        ben.tap()
        expectScreen("Ben Okafor")
        XCTAssertFalse(app.buttons["settle-up"].exists, "Ben owes me: nothing for me to settle")

        let pending = app.buttons["pending-settlement"]
        XCTAssertTrue(pending.waitForExistence(timeout: 5))
        pending.tap()
        expectScreen("Payment")
        XCTAssertTrue(app.buttons["settlement-confirm"].waitForExistence(timeout: 5), "I was paid, so I can confirm")
        app.buttons["Done"].tap()
        expectScreen("Ben Okafor")

        // His rejected try is listed too, and opens.
        let rejected = app.buttons["pair-payment-s-rejected"]
        XCTAssertTrue(rejected.waitForExistence(timeout: 5))
        rejected.tap()
        expectScreen("Payment")
        XCTAssertTrue(app.staticTexts["Nothing arrived on my account"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        expectScreen("Ben Okafor")
    }

    func testPaymentsOpenFromBalancesAndEachOpensItsDetail() {
        launch()
        openBalances()

        let payments = app.buttons["Payments"]
        XCTAssertTrue(payments.waitForExistence(timeout: 5))
        payments.tap()
        expectScreen("Payments")
        XCTAssertTrue(app.staticTexts["Waiting for you"].waitForExistence(timeout: 5))

        app.buttons["settlement-s-rejected"].tap()
        expectScreen("Payment")
        XCTAssertTrue(app.staticTexts["Nothing arrived on my account"].waitForExistence(timeout: 5), "the reason")
        XCTAssertFalse(app.buttons["settlement-confirm"].exists, "a decided payment offers nothing")
        app.buttons["Done"].tap()
        expectScreen("Payments")

        goBack(to: "Balances")
    }

    // MARK: Settings

    func testThePlanListFiltersAndSortsByDate() {
        launch()
        let lisbon = app.staticTexts["Lisbon long weekend"]
        let tokyo = app.staticTexts["Tokyo"]
        XCTAssertTrue(lisbon.waitForExistence(timeout: 5))

        // The sample plans' dates are fixed: Lisbon (Dec 2026) is past for good, Tokyo (Apr 2027) starts later.
        app.buttons["plan-filter-PAST"].tap()
        XCTAssertTrue(lisbon.waitForExistence(timeout: 5), "a past plan is under Past")
        app.buttons["plan-filter-UPCOMING"].tap()
        XCTAssertTrue(waitUntilGone(lisbon), "a past plan is not upcoming")
        app.buttons["plan-filter-ALL"].tap()
        XCTAssertTrue(lisbon.waitForExistence(timeout: 5))

        app.buttons["plan-sort"].tap()
        app.buttons["Newest to oldest"].tap()
        XCTAssertTrue(tokyo.waitForExistence(timeout: 5))
        XCTAssertLessThan(tokyo.frame.minY, lisbon.frame.minY, "newest start date first")
    }

    private func waitUntilGone(_ element: XCUIElement) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: 5) == .completed
    }

    func testTheTotalOpensWhoPaidWhat() {
        launch()
        openPlan()
        tapText("Expenses")
        expectScreen("Expenses")

        let total = app.buttons["open-spending"]
        XCTAssertTrue(total.waitForExistence(timeout: 5), "the plan's total is on the expenses list")
        total.tap()
        expectScreen("Who paid what")
        XCTAssertTrue(app.descendants(matching: .any)["spending-total"].waitForExistence(timeout: 5))
        let annaId = "0193a000-0000-7000-8000-00000000000a"
        XCTAssertTrue(app.descendants(matching: .any)["spending-person-\(annaId)"].waitForExistence(timeout: 5),
                      "the first person's part is on screen")
        // Rows below the fold are only built once scrolled to.
        let maya = app.descendants(matching: .any)["spending-person-\(mayaId)"]
        for _ in 0..<4 where !maya.exists { app.swipeUp() }
        XCTAssertTrue(maya.waitForExistence(timeout: 5), "every member has their own part")
        goBack(to: "Expenses")
    }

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

    // MARK: Guests

    func testAGuestCanBeAddedInPlanSettings() {
        launch()
        openPlan()
        let settings = app.buttons["Plan settings"]
        if !settings.waitForExistence(timeout: 2) {
            app.navigationBars["Lisbon long weekend"].buttons.element(boundBy: app.navigationBars["Lisbon long weekend"].buttons.count - 1).tap()
        }
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        expectScreen("Plan settings")

        let add = app.buttons["add-guest"]
        for _ in 0..<3 where !add.isHittable { app.swipeUp() }
        add.tap()
        let name = app.textFields["guest-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Dora")
        app.navigationBars["Add guest"].buttons["Add"].tap()

        XCTAssertTrue(app.staticTexts["Dora"].waitForExistence(timeout: 5), "the guest is in the members list")
        XCTAssertTrue(app.descendants(matching: .any)["guest-badge"].exists)
    }

    func testAGuestCanBeAddedFromThePlanScreen() {
        launch()
        openPlan()

        let add = app.buttons["plan-add-guest"]
        for _ in 0..<4 where !add.isHittable { app.swipeUp() }
        XCTAssertTrue(add.waitForExistence(timeout: 5), "under the members list")
        add.tap()
        let name = app.textFields["guest-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Dora")
        app.navigationBars["Add guest"].buttons["Add"].tap()

        XCTAssertTrue(app.staticTexts["Dora"].waitForExistence(timeout: 5), "the guest is in the members list at once")
        XCTAssertTrue(app.descendants(matching: .any)["guest-badge"].exists)
        expectScreen("Lisbon long weekend")
    }

    // MARK: Solo mode

    func testAPlanWithOnlyMeShowsSpendingWithoutBalances() {
        launch()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Sunday hike")).firstMatch
        for _ in 0..<4 where !row.exists { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertFalse(row.label.contains("Settled"), "alone, the row shows no balance: \(row.label)")

        row.tap()
        expectScreen("Sunday hike")
        XCTAssertTrue(app.staticTexts["Expenses"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Settled"].exists, "no balance on the plan screen")

        tapText("Expenses")
        expectScreen("Expenses")
        XCTAssertTrue(app.descendants(matching: .any)["expenses-solo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["open-spending"].exists, "the total stays")
        XCTAssertFalse(app.buttons["open-balances"].exists)

        app.navigationBars["Expenses"].buttons["Add expense"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["expense-solo"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Paid by"].exists)
        XCTAssertFalse(app.staticTexts["Shared by"].exists)

        let title = app.textFields["What for, e.g. Dinner at Ramiro"]
        title.tap()
        title.typeText("Snacks")
        let amount = app.textFields["Amount"]
        amount.tap()
        amount.typeText("24")
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Snacks"].waitForExistence(timeout: 5), "the new expense is on the list")
        XCTAssertTrue(app.buttons["open-spending"].label.contains("24"), app.buttons["open-spending"].label)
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

    private func openBalances() {
        openPlan()
        tapText("Expenses")
        expectScreen("Expenses")
        let balances = app.buttons["open-balances"]
        XCTAssertTrue(balances.waitForExistence(timeout: 5))
        balances.tap()
        expectScreen("Balances")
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
