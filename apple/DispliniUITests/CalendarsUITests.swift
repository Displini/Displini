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
        tapWhenStill(app.descendants(matching: .any)["eventCalendar"].firstMatch)
        tapWhenStill(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Family'")).firstMatch)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        capture("42-task-in-calendar")
        app.buttons["Save"].firstMatch.tap()

        tapWhenStill(app.buttons["List"].firstMatch)
        let dinner = app.buttons["Mark Dinner as done"].firstMatch
        XCTAssertTrue(dinner.waitForExistence(timeout: 5))

        // Off hides it here, but not on To Do.
        toggleFamily(in: app)
        // Not "Nothing planned": the simulator's own calendar has holidays, once another test has connected it.
        XCTAssertTrue(dinner.waitForNonExistence(timeout: 5))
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

    #if os(iOS)
    /// Uses the calendars of the simulator itself, so it takes its own event away again.
    func testEventGoesIntoAConnectedCalendar() throws {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .calendar)
        app.launchArguments = ["-resetData"]
        app.launch()
        XCTAssertTrue(app.buttons["Calendar"].firstMatch.waitForExistence(timeout: 20))
        tapWhenStill(app.buttons["Calendar"].firstMatch)
        tapWhenStill(app.buttons["addButton"].firstMatch)
        let title = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let name = "Lunch \(Int.random(in: 1000...9999))"
        title.tap()
        title.typeText(name)
        capture("44-event-only-in-displini")

        // The month behind the editor has a button with the same name.
        tapWhenStill(app.buttons["connectForEvent"].firstMatch)
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Full Access"].firstMatch
        // A busy simulator takes a while to ask.
        XCTAssertTrue(allow.waitForExistence(timeout: 30))
        allow.tap()
        XCTAssertTrue(app.buttons["connectForEvent"].firstMatch.waitForNonExistence(timeout: 10))
        tapWhenStill(app.descendants(matching: .any)["eventCalendar"].firstMatch)
        XCTAssertTrue(app.staticTexts["Only in Displini"].firstMatch.waitForExistence(timeout: 5))
        capture("45-calendar-choice")
        // A new simulator has one calendar that events can go in, with one of these names.
        let device = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label IN {'Calendar', 'Home', 'Work'} AND NOT elementType IN %@", [9, 74] as [Int]))
            .allElementsBoundByIndex.last { $0.isHittable && $0.frame.minY > 150 && $0.frame.maxY < app.frame.maxY - 100 }
        tapWhenStill(try XCTUnwrap(device))
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Important"].exists)
        capture("46-event-for-a-connected-calendar")
        tapWhenStill(app.buttons["Save"].firstMatch)

        // On To Do it can be ticked off, like a task.
        tapWhenStill(app.buttons["To Do"].firstMatch)
        let mark = app.buttons["Mark \(name) as done"].firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 10))
        for _ in 0..<4 where !mark.isHittable { app.swipeUp() }
        tapWhenStill(mark)
        XCTAssertTrue(app.buttons["Mark \(name) as not done"].firstMatch.waitForExistence(timeout: 5))
        capture("46-event-done-on-to-do")
        tapWhenStill(app.buttons["Calendar"].firstMatch)

        for (index, mode) in ["Month", "Week", "3 Days", "List", "Day"].enumerated() {
            tapWhenStill(app.buttons[mode].firstMatch)
            capture("47-\(index)-connected-event")
        }
        tapWhenStill(app.buttons[name].firstMatch)
        let delete = app.buttons["Delete Event"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        capture("48-event-details")
        tapWhenStill(delete)
        tapWhenStill(app.buttons.matching(identifier: "Delete Event").allElementsBoundByIndex.last { $0.isHittable } ?? delete)
        XCTAssertTrue(app.buttons[name].firstMatch.waitForNonExistence(timeout: 10))
    }
    #endif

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
