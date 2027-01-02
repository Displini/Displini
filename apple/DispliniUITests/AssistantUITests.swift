import XCTest

/// The AI tab on a device without Apple Intelligence, where every answer is always the same.
@MainActor
final class AssistantUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTypedLineBecomesATask() {
        let app = launchAssistant()
        capture("50-assistant")
        send("Dentist tomorrow 14:00", in: app)
        let add = app.buttons["Add Dentist"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        capture("51-assistant-proposal")
        tapWhenStill(add)
        XCTAssertTrue(add.waitForNonExistence(timeout: 5), "The proposal was not accepted")

        // Typing it again on the same day and time tells about the overlap.
        send("Lunch tomorrow 14:00", in: app)
        XCTAssertTrue(app.staticTexts["At the same time as Dentist"].firstMatch.waitForExistence(timeout: 5))

        // An answer in words does the same as the buttons.
        send("No, at 16:00 instead", in: app)
        send("yes", in: app)
        XCTAssertTrue(app.staticTexts["Done."].firstMatch.waitForExistence(timeout: 5))

        // Clear words work without the language model.
        send("What do I have tomorrow?", in: app)
        XCTAssertTrue(starting("Tomorrow, you have", in: app).waitForExistence(timeout: 5))
        send("Delete the dentist", in: app)
        capture("52-assistant-delete")
        tapWhenStill(app.buttons["Delete Dentist"].firstMatch)
        XCTAssertTrue(app.buttons["Delete Dentist"].waitForNonExistence(timeout: 5))
    }

    func testRemembersWhatItIsAbout() {
        let app = launchAssistant()
        send("I need to buy a present when I get paid", in: app)
        XCTAssertTrue(starting("Which day do you get paid?", in: app).waitForExistence(timeout: 5))
        send("tomorrow", in: app)
        XCTAssertTrue(app.buttons["Add Buy a present"].firstMatch.waitForExistence(timeout: 5))
        capture("53-assistant-payday")
        send("Another day", in: app)
        XCTAssertTrue(app.buttons["Add Buy a present"].firstMatch.waitForExistence(timeout: 5))
        send("yes", in: app)
        XCTAssertTrue(app.staticTexts["Done."].firstMatch.waitForExistence(timeout: 5))
        // The task is in the planner now, and "it" is still the present.
        send("Delete it", in: app)
        XCTAssertTrue(app.buttons["Delete Buy a present"].firstMatch.waitForExistence(timeout: 5))
    }

    func testReadyMadeAnswers() {
        let app = launchAssistant()
        // The day starts with questions. After the first one the page is about the day.
        XCTAssertTrue(app.staticTexts["Ask me"].exists)
        XCTAssertFalse(app.buttons["More questions"].exists)
        tapWhenStill(app.buttons["When am I free?"].firstMatch)
        XCTAssertTrue(app.staticTexts["Nothing left today"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Ask me"].exists)
        capture("56-assistant-asked")
        tapWhenStill(app.buttons["More questions"].firstMatch)
        tapWhenStill(app.buttons["What is left today?"].firstMatch)
        XCTAssertTrue(app.staticTexts["Nothing is planned for today."].waitForExistence(timeout: 5))

        // Without a day it becomes a reminder, which can then be planned.
        send("Buy stamps", in: app)
        tapWhenStill(app.buttons["Add Buy stamps"].firstMatch)
        XCTAssertTrue(app.buttons["Add Buy stamps"].waitForNonExistence(timeout: 5))
        tapWhenStill(app.buttons["More questions"].firstMatch)
        tapWhenStill(app.buttons["What did I miss?"].firstMatch)
        XCTAssertTrue(starting("You're up to date", in: app).waitForExistence(timeout: 5))
        send("How are you?", in: app)
        XCTAssertTrue(starting("I can't answer free questions", in: app).waitForExistence(timeout: 5))

        // The same day it doesn't start over, also when the conversation is gone.
        app.terminate()
        app.launchArguments = ["-noLanguageModel"]
        app.launch()
        tapWhenStill(app.buttons["AI"].firstMatch)
        XCTAssertTrue(app.buttons["More questions"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Ask me"].exists)
        capture("57-assistant-later-that-day")
    }

    func testSeveralSuggestionsHaveOneButton() {
        let app = launchAssistant(arguments: ["-appearance", "dark"])
        capture("58-assistant-at-night")
        for title in ["Buy stamps", "Call the bank"] {
            send(title, in: app)
            tapWhenStill(app.buttons["Add \(title)"].firstMatch)
            XCTAssertTrue(app.buttons["Add \(title)"].waitForNonExistence(timeout: 5))
        }
        // On tomorrow, because late in the evening today has no room for both.
        tapWhenStill(app.buttons["Calendar"].firstMatch)
        tapWhenStill(app.buttons["Month"].firstMatch)
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        tapWhenStill(app.buttons[tomorrow.formatted(date: .complete, time: .omitted)].firstMatch)
        tapWhenStill(app.buttons["AI"].firstMatch)
        tapWhenStill(app.buttons["More questions"].firstMatch)
        tapWhenStill(app.buttons["Plan my reminders"].firstMatch)
        let both = app.buttons["Add both"].firstMatch
        XCTAssertTrue(both.waitForExistence(timeout: 5))
        capture("59-assistant-two-at-night")
        tapWhenStill(app.buttons["Choose"].firstMatch)
        tapWhenStill(app.buttons["Add Buy stamps"].firstMatch)
        XCTAssertTrue(app.buttons["Add Buy stamps"].waitForNonExistence(timeout: 5))
        tapWhenStill(app.buttons["Add Call the bank"].firstMatch)
        XCTAssertTrue(app.buttons["Add Call the bank"].waitForNonExistence(timeout: 5))
    }

    /// An open reminder makes the assistant offer a plan by itself, on To Do and on its own tab.
    func testOffersAPlanByItself() {
        let app = launchAssistant()
        send("Buy stamps", in: app)
        tapWhenStill(app.buttons["Add Buy stamps"].firstMatch)
        XCTAssertTrue(app.buttons["Add Buy stamps"].waitForNonExistence(timeout: 5))
        // In the evening it offers to plan tomorrow. With little time left today it offers nothing.
        let offers = app.buttons.matching(NSPredicate(format: "label IN {\"Make today's plan\", 'Plan tomorrow'}")).firstMatch
        guard offers.waitForExistence(timeout: 5) else { return XCTAssertTrue(isLate, "No idea was offered") }
        tapWhenStill(app.buttons["To Do"].firstMatch)
        let line = app.buttons["ideaLine"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        capture("54-idea-on-to-do")
        tapWhenStill(line)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'could look'")).firstMatch.waitForExistence(timeout: 10))
        capture("55-assistant-plan")
        tapWhenStill(app.buttons["Add Buy stamps"].firstMatch)
        XCTAssertTrue(app.buttons["Add Buy stamps"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(offers.waitForNonExistence(timeout: 5), "The idea stays after it was carried out")
    }

    private var isLate: Bool { Calendar.current.component(.hour, from: Date()) >= 17 }

    private func launchAssistant(arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetData", "-noLanguageModel"] + arguments
        app.launch()
        let wakeUp = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wake up'")).firstMatch
        XCTAssertTrue(wakeUp.waitForExistence(timeout: 20))
        tapWhenStill(app.buttons["AI"].firstMatch)
        XCTAssertTrue(app.buttons["Plan my reminders"].firstMatch.waitForExistence(timeout: 10))
        return app
    }

    private func send(_ text: String, in app: XCUIApplication) {
        let field = app.descendants(matching: .any)["askAssistant"].firstMatch
        tapWhenStill(field)
        field.typeText(text)
        tapWhenStill(app.buttons["Send"].firstMatch)
    }

    private func starting(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    private func tapWhenStill(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(element) is missing")
        var frame = element.frame
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.2)
            if element.frame == frame, element.isHittable { break }
            frame = element.frame
        }
        element.tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
