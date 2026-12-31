import XCTest

/// Puts the widget on the simulator's home screen, as a person would.
@MainActor
final class WidgetUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTaskIsTickedOffInTheWidget() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetData"]
        app.launch()
        let add = app.buttons["addButton"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        add.tap()
        let field = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Water the plants")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark Water the plants as done"].waitForExistence(timeout: 10))

        XCUIDevice.shared.press(.home)
        addWidget()
        let tick = springboard.descendants(matching: .any)["Mark Water the plants as done"].firstMatch
        XCTAssertTrue(tick.waitForExistence(timeout: 30))
        capture("widget-1-open")
        tick.tap()
        let undo = springboard.descendants(matching: .any)["Mark Water the plants as not done"].firstMatch
        let isGone = tick.waitForNonExistence(timeout: 15)
        capture("widget-2-done")
        XCTAssertTrue(isGone || undo.exists)

        // Without the argument that would delete the task.
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["Mark Water the plants as not done"].waitForExistence(timeout: 20))
    }

    func testAWidgetOpensItsOwnScreen() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetData"]
        for (link, title) in [("reminders", "Reminders"), ("assistant", "AI Assistant"), ("food", "Food")] {
            app.open(URL(string: "displini://\(link)")!)
            // The tabs lie next to each other, so only the one on screen can be tapped.
            // Reminders has a header of its own instead of a navigation bar.
            let bar = link == "reminders"
                ? app.descendants(matching: .any)["remindersTitle"].firstMatch : app.navigationBars[title].firstMatch
            XCTAssertTrue(bar.waitForExistence(timeout: 20), title)
            let isOnScreen = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: bar)
            wait(for: [isOnScreen], timeout: 10)
        }
    }

    private func addWidget() {
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 10))
        let edit = springboard.buttons["Edit"].firstMatch
        // An empty place, between the apps and the dock.
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2)
        XCTAssertTrue(edit.waitForExistence(timeout: 10))
        edit.tap()
        let addWidget = springboard.buttons["Add Widget"].firstMatch
        XCTAssertTrue(addWidget.waitForExistence(timeout: 10))
        addWidget.tap()

        let search = springboard.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        search.typeText("Displini")
        let result = springboard.collectionViews.cells.matching(NSPredicate(format: "label CONTAINS 'Displini'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 20))
        result.tap()
        let confirm = springboard.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 20))
        capture("widget-0-gallery")
        confirm.tap()
        let done = springboard.buttons["Done"].firstMatch
        if done.waitForExistence(timeout: 10) { done.tap() }
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
