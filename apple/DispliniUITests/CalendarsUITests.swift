import XCTest

@MainActor
final class CalendarsUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testOwnCalendarGroupsAndHidesTasks() {
        groupsAndHidesTasks(arguments: [])
    }

    /// Sync needs tasks and trackers in two files. The screens must not notice.
    func testScreensWorkWithTheFilesForSync() {
        groupsAndHidesTasks(arguments: ["-splitStore"])
    }

    private func groupsAndHidesTasks(arguments: [String]) {
        let app = XCUIApplication()
        app.launchArguments = ["-resetData"] + arguments
        app.launch()
        let wakeUp = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wake up'")).firstMatch
        XCTAssertTrue(wakeUp.waitForExistence(timeout: 20))

        tapWhenStill(app.buttons["Calendar"].firstMatch)
        tapWhenStill(app.buttons["calendarsButton"].firstMatch)
        tapWhenStill(app.buttons["New Calendar"].firstMatch)
        let name = app.textFields["calendarName"].firstMatch
        tapWhenStill(name)
        name.typeText("Family")
        capture("40-new-calendar")
        tapWhenStill(app.buttons["Save"].firstMatch)
        let show = app.switches["Show Family"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        capture("41-calendars")
        closeCalendars(in: app)

        tapWhenStill(app.buttons["addButton"].firstMatch)
        let title = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("Dinner")
        let picker = app.descendants(matching: .any)["taskCalendar"].firstMatch
        for _ in 0..<5 where !(picker.exists && picker.isHittable) {
            app.swipeUp()
            // While the form still moves, the row can go away between the two checks, which fails the test.
            Thread.sleep(forTimeInterval: 1)
        }
        tapWhenStill(picker)
        tapWhenStill(app.buttons["Family"].firstMatch)
        capture("42-task-in-calendar")
        app.buttons["Save"].firstMatch.tap()

        tapWhenStill(app.buttons["List"].firstMatch)
        let dinner = app.buttons["Mark Dinner as done"].firstMatch
        XCTAssertTrue(dinner.waitForExistence(timeout: 5))

        // Off hides it here, but not on To Do.
        toggleFamily(in: app)
        XCTAssertTrue(app.staticTexts["Nothing planned"].firstMatch.waitForExistence(timeout: 5))
        capture("43-hidden")
        tapWhenStill(app.buttons["To Do"].firstMatch)
        XCTAssertTrue(dinner.waitForExistence(timeout: 5))
        XCTAssertTrue(dinner.isHittable)

        // The task outlives its calendar, and shows again.
        tapWhenStill(app.buttons["Calendar"].firstMatch)
        tapWhenStill(app.buttons["calendarsButton"].firstMatch)
        tapWhenStill(app.buttons["Edit Family"].firstMatch)
        tapWhenStill(app.buttons["Delete"].firstMatch)
        let confirm = app.buttons.matching(identifier: "Delete")
        let two = expectation(for: NSPredicate(format: "count > 1"), evaluatedWith: confirm)
        wait(for: [two], timeout: 5)
        // The form's own button lies behind the question. Which of the two comes first differs between iOS versions.
        let onTop = confirm.allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(onTop)
        if let onTop { tapWhenStill(onTop) }
        XCTAssertTrue(app.buttons["Edit Family"].firstMatch.waitForNonExistence(timeout: 5))
        closeCalendars(in: app)
        XCTAssertTrue(dinner.waitForExistence(timeout: 5))
    }

    private func toggleFamily(in app: XCUIApplication) {
        tapWhenStill(app.buttons["calendarsButton"].firstMatch)
        let show = app.switches["Show Family"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        let control = show.switches.firstMatch
        tapWhenStill(control.exists ? control : show)
        closeCalendars(in: app)
    }

    private func closeCalendars(in app: XCUIApplication) {
        let done = app.buttons["Done"].firstMatch
        tapWhenStill(done)
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
    }

    private func tapWhenStill(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        var last = CGRect.null
        let deadline = Date(timeIntervalSinceNow: 5)
        // Twice, because a busy simulator can pause halfway.
        var timesStill = 0
        while timesStill < 2, Date() < deadline {
            timesStill = element.frame == last ? timesStill + 1 : 0
            last = element.frame
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTAssertEqual(element.frame, last, "The element keeps moving")
        element.tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
