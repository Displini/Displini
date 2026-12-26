import XCTest

@MainActor
final class PlannerUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testAddCompleteAndKeepATask() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetData"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Nothing planned"].waitForExistence(timeout: 20))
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

    private func addTask(_ title: String, in app: XCUIApplication) {
        app.navigationBars.buttons["Add Task"].firstMatch.tap()
        let field = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(title)
        if title == "Morning run" { capture("editor") }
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
