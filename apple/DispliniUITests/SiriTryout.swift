import XCTest

@MainActor
final class SiriTryout: XCTestCase {
    func testSiri() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetData"]
        app.launch()
        _ = app.buttons["addButton"].firstMatch.waitForExistence(timeout: 20)
        sleep(5)
        for (index, words) in ["Add a task in Displini", "Dentist tomorrow at 3 PM", "What's on tomorrow in Displini"].enumerated() {
            XCUIDevice.shared.siriService.activate(voiceRecognitionText: words)
            sleep(9)
            capture("siri-\(index)")
        }
        XCUIDevice.shared.press(.home)
        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        shortcuts.launch()
        sleep(6)
        capture("shortcuts")
        print("SHORTCUTS", shortcuts.debugDescription.prefix(6000))
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
