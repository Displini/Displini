import XCTest

@MainActor
final class PartnerUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetData"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["To Do"].firstMatch.waitForExistence(timeout: 20))
        return app
    }

    /// Linking doesn't work yet, so nobody may see a button for it.
    func testButtonIsHiddenUntilLinkingWorks() {
        let app = launch()
        XCTAssertTrue(app.buttons["featuresButton"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["partnerButton"].exists)
    }

    func testExplainsLinkingAndWhatIsShared() {
        let app = launch("-partnerPreview")
        open(app.buttons["partnerButton"].firstMatch)
        XCTAssertTrue(app.staticTexts["Plan together"].firstMatch.waitForExistence(timeout: 5))
        capture("80-partner-introduction")
        open(app.buttons["What you share"].firstMatch)
        let hours = app.switches["Work and school hours"].firstMatch
        XCTAssertTrue(hours.waitForExistence(timeout: 5))
        XCTAssertEqual(hours.value as? String, "0")
        capture("81-what-you-share")
    }

    func testShowsThePartnersTasks() {
        let app = launch("-partnerPreview", "-partnerLinked")
        capture("82-partner-button")
        open(app.buttons["partnerButton"].firstMatch)
        let task = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Groceries'")).firstMatch
        XCTAssertTrue(task.waitForExistence(timeout: 5))
        capture("83-partner-tasks")
    }

    private func open(_ button: XCUIElement) {
        XCTAssertTrue(button.waitForExistence(timeout: 10), "\(button) is missing")
        let ready = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: button)
        wait(for: [ready], timeout: 10)
        button.tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
