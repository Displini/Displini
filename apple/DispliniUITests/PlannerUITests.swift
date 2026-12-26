import XCTest

@MainActor
final class PlannerUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testAddCompleteAndKeepATask() {
        let app = launchEmpty()
        capture("1-empty")

        addTask("Morning run", in: app)
        addTask("Write plan", in: app)
        capture("2-timeline")

        app.buttons["Mark Morning run as done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark Morning run as not done"].waitForExistence(timeout: 5))
        capture("3-done")

        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["Mark Morning run as not done"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Mark Write plan as done"].exists)
    }

    func testReminderCanBeScheduled() {
        let app = launchEmpty()
        openTab("Reminders", in: app)
        let field = app.textFields["newReminder"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Buy milk\n")
        XCTAssertTrue(app.buttons["Mark Buy milk as done"].waitForExistence(timeout: 5))
        capture("4-reminders")

        // Opens the row, not its tick box.
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Buy milk' AND NOT label BEGINSWITH 'Mark'")).firstMatch.tap()
        let schedule = app.switches["Schedule"].firstMatch
        XCTAssertTrue(schedule.waitForExistence(timeout: 5))
        turnOn(schedule)
        XCTAssertTrue(app.switches["All day"].waitForExistence(timeout: 5))
        capture("5-schedule")
        app.buttons["Save"].firstMatch.tap()

        XCTAssertTrue(app.buttons["Mark Buy milk as done"].waitForNonExistence(timeout: 5))
        openTab("To Do", in: app)
        XCTAssertTrue(app.buttons["Mark Buy milk as done"].waitForExistence(timeout: 5))
    }

    func testAssistantPlansReminders() {
        let app = launchEmpty()
        openTab("Reminders", in: app)
        let field = app.textFields["newReminder"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Call the bank\n")
        openTab("AI", in: app)
        app.buttons["Plan my reminders"].firstMatch.tap()
        let add = app.buttons["Add Call the bank"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        capture("8-assistant")
        add.tap()
        openTab("To Do", in: app)
        XCTAssertTrue(app.buttons["Mark Call the bank as done"].waitForExistence(timeout: 5))
    }

    func testRepeatingTaskIsDoneOneDayAtATime() {
        let app = launchEmpty()
        addTask("Stretch", in: app) {
            let repeats = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Repeat'")).firstMatch
            self.scroll(to: repeats, in: app)
            repeats.tap()
            app.buttons["Every day"].firstMatch.tap()
        }
        app.buttons["Mark Stretch as done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark Stretch as not done"].waitForExistence(timeout: 5))

        openTab("Calendar", in: app)
        XCTAssertTrue(app.buttons["Next month"].waitForExistence(timeout: 5))
        capture("6-calendar")
        app.buttons["Next month"].firstMatch.tap()
        let open = app.buttons["Mark Stretch as done"].firstMatch
        scroll(to: open, in: app)
        XCTAssertTrue(open.exists)
        capture("7-next-month")
    }

    private func launchEmpty() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetData"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Nothing planned"].waitForExistence(timeout: 20))
        return app
    }

    private func openTab(_ name: String, in app: XCUIApplication) {
        let tab = app.buttons[name].firstMatch
        // The bar is hidden while typing. Scrolling puts the keyboard away.
        if !tab.waitForExistence(timeout: 2) { app.swipeDown() }
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.tap()
    }

    /// Taps the control itself, because tapping the middle of the row does nothing.
    private func turnOn(_ toggle: XCUIElement) {
        let control = toggle.switches.firstMatch
        (control.exists ? control : toggle).tap()
    }

    private func scroll(to element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<5 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    private func addTask(_ title: String, in app: XCUIApplication, fillIn: () -> Void = {}) {
        app.buttons["addButton"].firstMatch.tap()
        let field = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(title)
        if title == "Morning run" { capture("editor") }
        fillIn()
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark \(title) as done"].waitForExistence(timeout: 10))
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
