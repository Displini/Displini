import XCTest

@MainActor
final class WatchUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTickOffATaskAndSeeTomorrow() {
        let app = XCUIApplication()
        app.launchArguments = ["-sampleDay"]
        app.launch()

        // The list opens at what comes now, so which task is on screen depends on the time.
        XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 30))
        capture("watch-1-today")

        let task = app.buttons["Mark Call mom as done"].firstMatch
        scroll(to: task, in: app)
        task.tap()
        XCTAssertTrue(app.buttons["Mark Call mom as not done"].firstMatch.waitForExistence(timeout: 5))
        capture("watch-2-done")

        let tomorrow = app.buttons["Tomorrow"].firstMatch
        scroll(to: tomorrow, in: app)
        tomorrow.tap()
        XCTAssertTrue(app.buttons["Mark Dentist as done"].firstMatch.waitForExistence(timeout: 5))
        capture("watch-3-tomorrow")
    }

    private func scroll(to element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists && element.isHittable)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
