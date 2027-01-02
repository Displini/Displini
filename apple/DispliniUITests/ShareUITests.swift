import XCTest

/// Saves a page from Safari with the Share button.
@MainActor
final class ShareUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testAPageFromSafariBecomesAReminder() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetData"]
        app.launch()
        XCTAssertTrue(app.buttons["addButton"].firstMatch.waitForExistence(timeout: 20))

        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.open(URL(string: "https://example.com")!)
        openShareSheet(in: safari)
        let displini = safari.cells["Displini"].firstMatch
        XCTAssertTrue(displini.waitForExistence(timeout: 20))
        capture("share-1-sheet")
        displini.tap()

        let title = safari.descendants(matching: .any)["sharedTitle"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        capture("share-2-displini")
        XCTAssertEqual(title.value as? String, "Example Domain")
        safari.buttons["addShared"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))

        // Without the argument that would delete it.
        app.launchArguments = []
        app.activate()
        app.descendants(matching: .any)["Reminders"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark Example Domain as done"].waitForExistence(timeout: 20))
        capture("share-3-reminder")
    }

    /// The button is in the bar or behind the three dots, depending on the version of iOS and the size of the screen.
    private func openShareSheet(in safari: XCUIApplication) {
        let share = safari.buttons["ShareButton"].firstMatch
        if !share.waitForExistence(timeout: 20) {
            let more = safari.buttons["MoreMenuButton"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 10))
            more.tap()
        }
        let button = share.exists ? share : safari.buttons["Share"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
