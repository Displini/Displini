import XCTest

@MainActor
final class PlannerUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testAddCompleteAndKeepATask() {
        let app = launchEmpty()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wake up'")).firstMatch.exists)
        capture("1-empty")

        addTask("Morning run", in: app)
        addTask("Write plan", in: app)
        capture("2-timeline")

        // Late in the evening new tasks are at the bottom, behind the bar.
        let run = app.buttons["Mark Morning run as done"].firstMatch
        scroll(to: run, in: app)
        tapWhenStill(run)
        XCTAssertTrue(app.buttons["Mark Morning run as not done"].waitForExistence(timeout: 5))
        capture("3-done")

        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["Mark Morning run as not done"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Mark Write plan as done"].exists)
    }

    /// The buttons on an alert do their work while the app is in the background.
    func testAnAlertCanBeSnoozedAndDone() {
        let app = launchEmpty(arguments: ["-alertsSoon"])
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        addTask("Water the plants", in: app) {
            let alert = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Alert'")).firstMatch
            scroll(to: alert, in: app)
            tapWhenStill(alert)
            tapWhenStill(app.buttons["At start"].firstMatch)
            // Only the first time on a simulator.
            let allow = springboard.buttons["Allow"].firstMatch
            if allow.waitForExistence(timeout: 10) { allow.tap() }
        }
        XCUIDevice.shared.press(.home)

        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Water the plants' AND label CONTAINS 'Starts'")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 30))
        banner.press(forDuration: 1.5)
        let snooze = springboard.buttons["Snooze for 10 minutes"].firstMatch
        XCTAssertTrue(snooze.waitForExistence(timeout: 10))
        capture("alert-buttons")
        snooze.tap()
        XCTAssertTrue(snooze.waitForNonExistence(timeout: 10))

        // With this launch argument it is back after seconds.
        XCTAssertTrue(banner.waitForExistence(timeout: 30))
        banner.press(forDuration: 1.5)
        let done = springboard.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 10))

        app.activate()
        XCTAssertTrue(app.buttons["Mark Water the plants as not done"].waitForExistence(timeout: 20))
    }

    func testWeatherIsNextToAllDay() {
        let app = launchEmpty(arguments: ["-sampleWeather", "-showsWeather", "YES"])
        let weather = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Weather now: rain'")).firstMatch
        XCTAssertTrue(weather.waitForExistence(timeout: 5))
        capture("weather")

        // Without the weather there is nothing that looks like it.
        app.terminate()
        app.launchArguments = ["-showsWeather", "NO", "-showsWater", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["Water"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(weather.exists)
        capture("no-weather")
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
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Buy milk' AND NOT label BEGINSWITH 'Mark' AND NOT label BEGINSWITH 'Schedule'")).firstMatch.tap()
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

    func testReminderWithATypedTimeIsPlanned() {
        let app = launchEmpty()
        openTab("Reminders", in: app)
        let field = app.textFields["newReminder"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Call mom tomorrow at 15:00")
        XCTAssertTrue(app.buttons["typed-day"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(hasTitle("Call mom", field), "The words stay in the title: \(field.value ?? "")")
        XCTAssertTrue(app.buttons["typed-time"].firstMatch.exists)
        capture("typed-reminder")
        field.typeText("\n")
        XCTAssertTrue(app.staticTexts["addedNote"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["typed-day"].firstMatch.exists)
        capture("typed-reminder-added")
        tapWhenStill(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Scheduled'")).firstMatch)
        XCTAssertTrue(app.buttons["Mark Call mom as done"].firstMatch.waitForExistence(timeout: 5))
        capture("typed-reminder-scheduled")
    }

    func testTypedDayAndTimeFillInTheTask() {
        let app = launchEmpty()
        app.buttons["addButton"].firstMatch.tap()
        let field = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Gym every Monday 7pm 45 min")
        XCTAssertTrue(app.buttons["typed-repeats"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["typed-time"].firstMatch.exists)
        XCTAssertTrue(app.buttons["typed-length"].firstMatch.exists)
        XCTAssertTrue(hasTitle("Gym", field), "The words stay in the title: \(field.value ?? "")")
        capture("typed-repeat")
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30))
        XCTAssertTrue(app.buttons["typed-repeats"].firstMatch.waitForNonExistence(timeout: 5))
        field.typeText("Dentist tomorrow 3pm")
        let day = app.buttons["typed-day"].firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        XCTAssertTrue(hasTitle("Dentist", field), "The words stay in the title: \(field.value ?? "")")
        capture("typed-date")
        // The word goes back to the title, and the task back to today.
        tapWhenStill(day)
        XCTAssertTrue(day.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["typed-time"].firstMatch.exists)
        XCTAssertTrue(hasTitle("Dentist tomorrow", field))
        capture("typed-date-kept")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark Dentist tomorrow as done"].firstMatch.waitForExistence(timeout: 10))
        capture("typed-date-saved")
    }

    func testAllDayTaskIsTickedOffInItsRow() {
        let app = launchEmpty()
        app.buttons["addButton"].firstMatch.tap()
        let field = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Call mom")
        tapWhenStill(app.buttons["iconAndColor"].firstMatch)
        tapWhenStill(app.buttons["All emojis"].firstMatch)
        let search = app.textFields["emojiSearch"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("lobster")
        tapWhenStill(app.buttons["lobster"].firstMatch)
        XCTAssertTrue(app.buttons["iconAndColor"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["iconAndColor"].firstMatch.value as? String, "🦞")
        app.buttons["iconAndColor"].firstMatch.tap()
        let allDay = app.switches["All day"].firstMatch
        scroll(to: allDay, in: app)
        turnOn(allDay)
        app.buttons["Save"].firstMatch.tap()

        let row = app.buttons["Mark Call mom as done"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture("29-all-day")
        row.tap()
        let done = app.buttons["Mark Call mom as not done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        // A swipe shows the same buttons as on the timeline.
        openEditor(of: "Call mom", in: app)
        XCTAssertTrue(app.navigationBars["Edit Task"].waitForExistence(timeout: 5))
    }

    /// Announcements, habits and tasks each have their own place, also in the small row of a scrolled day.
    func testWhatHasNoTimeIsShownByItsKind() {
        let app = launchEmpty()
        app.terminate()
        app.launchArguments = [
            "-sampleEvents", "-sampleWeather", "-showsWeather", "YES", "-showsWater", "YES", "-showsSteps", "YES",
        ]
        app.launch()
        let birthday = app.descendants(matching: .any)["Emma's birthday"].firstMatch
        XCTAssertTrue(birthday.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Mark Emma's birthday as done"].exists, "A birthday can be ticked off")
        XCTAssertLessThan(birthday.frame.maxY, app.buttons["Water"].firstMatch.frame.minY)
        let dayOff = app.buttons["Mark Day off as done"].firstMatch
        XCTAssertGreaterThan(dayOff.frame.minY, app.buttons["Water"].firstMatch.frame.maxY)
        addTask("Buy a present", in: app) {
            let allDay = app.switches["All day"].firstMatch
            scroll(to: allDay, in: app)
            turnOn(allDay)
        }
        capture("kinds")
        dayOff.tap()
        XCTAssertTrue(app.buttons["Mark Day off as not done"].firstMatch.waitForExistence(timeout: 5))
        // Makes the day long enough to scroll past everything without a time.
        for title in ["Walk", "Read", "Cook", "Clean"] { addTask(title, in: app) }
        app.swipeUp()
        app.swipeUp()
        XCTAssertFalse(app.buttons["Mark Buy a present as done"].firstMatch.isHittable, "The day is not scrolled far enough")
        capture("kinds-scrolled")
    }

    func testAllDayTaskWithAChecklistOpensAWindow() {
        let app = launchEmpty()
        app.buttons["addButton"].firstMatch.tap()
        let field = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Groceries\n")
        let allDay = app.switches["All day"].firstMatch
        scroll(to: allDay, in: app)
        turnOn(allDay)
        let addItem = app.buttons["Add Item"].firstMatch
        scroll(to: addItem, in: app)
        tapWhenStill(addItem)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        // Return goes on to the next item. The test types faster than that field is there, which no one does by hand.
        app.typeText("Bread\n")
        let next = app.textFields.matching(NSPredicate(format: "hasKeyboardFocus == true AND value != 'Bread'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 20), "No next item, keyboard: \(app.keyboards.count), fields: \(app.textFields.debugDescription)")
        app.typeText("Eggs")
        app.buttons["Save"].firstMatch.tap()

        let tile = app.buttons["Open Groceries"].firstMatch
        XCTAssertTrue(app.buttons["Mark Groceries as done"].firstMatch.exists)
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        capture("all-day-checklist")
        tile.tap()
        tapWhenStill(app.buttons["Bread"].firstMatch)
        XCTAssertEqual(app.buttons["completeTask"].firstMatch.label, "Mark as Done")
        capture("all-day-window")
        // The last item completes the task too.
        app.buttons["Eggs"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark as Not Done"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Edit"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Edit Task"].waitForExistence(timeout: 5))
    }

    func testReminderIsScheduledFromItsButton() {
        let app = launchEmpty()
        openTab("Reminders", in: app)
        let field = app.textFields["newReminder"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Book hotel\n")
        tapWhenStill(app.buttons["Schedule Book hotel"].firstMatch)
        let schedule = app.switches["Schedule"].firstMatch
        XCTAssertTrue(schedule.waitForExistence(timeout: 5))
        XCTAssertEqual(schedule.value as? String, "1")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark Book hotel as done"].waitForNonExistence(timeout: 5))
        tapWhenStill(app.buttons["Scheduled (1)"].firstMatch)
        XCTAssertTrue(app.buttons["Mark Book hotel as done"].waitForExistence(timeout: 5))
        capture("30-scheduled")
    }

    func testCancelAsksBeforeItThrowsAwayANewTask() {
        let app = launchEmpty()
        app.buttons["addButton"].firstMatch.tap()
        let field = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Half a task")
        app.buttons["Cancel"].firstMatch.tap()
        let discard = app.buttons["Discard"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        XCTAssertTrue(field.exists)
        tapWhenStill(discard)
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Mark Half a task as done"].exists)
    }

    #if os(iOS)
    /// Xcode's own check for names that VoiceOver can read and buttons that are large enough.
    func testTabsPassTheAccessibilityAudit() throws {
        let app = launchEmpty()
        addTask("Dentist", in: app)
        // Collects everything first, because the audit by itself stops at one problem and doesn't name the element.
        var problems: [String] = []
        for tab in ["To Do", "Reminders", "Calendar", "AI"] {
            openTab(tab, in: app)
            tapWhenStill(app.buttons[tab].firstMatch)
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait]) { issue in
                let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' \($0.frame)" } ?? "unknown element"
                problems.append("\(tab): \(issue.compactDescription), \(element)")
                return true
            }
        }
        XCTAssertTrue(problems.isEmpty, problems.joined(separator: " | "))
    }
    #endif

    func testCalendarShowsOneDay() {
        let app = launchEmpty()
        addTask("Dentist", in: app)
        openTab("Calendar", in: app)
        tapWhenStill(app.buttons["Day"].firstMatch)
        XCTAssertTrue(app.buttons["Dentist"].firstMatch.waitForExistence(timeout: 5))
        capture("31-calendar-day")
        openTab("To Do", in: app)
        tapWhenStill(app.buttons["Mark Dentist as done"].firstMatch)
        openTab("Calendar", in: app)
        XCTAssertTrue((app.buttons["Dentist"].firstMatch.value as? String ?? "").contains("Done"))
        turnCalendar(forward: true, in: app)
        XCTAssertTrue(app.buttons["Dentist"].firstMatch.waitForNonExistence(timeout: 5))
        turnCalendar(forward: false, in: app)
        XCTAssertTrue(app.buttons["Dentist"].firstMatch.waitForExistence(timeout: 5))
    }

    func testNewTaskKeepsItsIconFlagAndLength() {
        let app = launchEmpty()
        addTask("Birthday", in: app) {
            self.tapWhenStill(app.buttons["iconAndColor"].firstMatch)
            self.tapWhenStill(app.buttons["🎂"].firstMatch)
            self.capture("28-new-task-icons")
            app.buttons["iconAndColor"].firstMatch.tap()
            XCTAssertTrue(app.buttons["🎂"].firstMatch.waitForNonExistence(timeout: 5))
            // It still moves up while the icons close.
            let flag = app.buttons["Important"].firstMatch
            self.tapWhenStill(flag)
            XCTAssertTrue(flag.isSelected, "The flag did not turn on")
            let remind = app.buttons["15m before"].firstMatch
            XCTAssertTrue(remind.waitForExistence(timeout: 5), "Nothing offered a reminder")
            self.capture("60-editor-priority")
            self.tapWhenStill(remind)
            XCTAssertTrue(app.buttons["1h before"].firstMatch.waitForNonExistence(timeout: 5), "The offer stayed")
            let length = app.buttons["45m"].firstMatch
            self.scroll(to: length, in: app)
            self.tapWhenStill(length)
            self.capture("29-new-task")
        }
        openEditor(of: "Birthday", in: app)
        let look = app.buttons["iconAndColor"].firstMatch
        XCTAssertTrue(look.waitForExistence(timeout: 5))
        XCTAssertEqual(look.value as? String, "🎂")
        XCTAssertTrue(app.buttons["Important"].firstMatch.isSelected, "The flag was not saved")
        let length = app.buttons["45m"].firstMatch
        scroll(to: length, in: app)
        XCTAssertTrue(length.isSelected)
    }

    func testTaskKeepsItsLocation() {
        let app = launchEmpty()
        addTask("Dentist", in: app) {
            self.scroll(to: app.buttons["location"].firstMatch, in: app)
            self.tapWhenStill(app.buttons["location"].firstMatch)
            let search = app.textFields["placeSearch"].firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            search.tap()
            // Typed words work without a connection, so this doesn't depend on Apple Maps.
            search.typeText("Main Street 1")
            self.tapWhenStill(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Use '")).firstMatch)
            XCTAssertTrue(app.buttons["Remove Location"].firstMatch.waitForExistence(timeout: 5))
            self.capture("40-editor-location")
        }
        XCTAssertTrue(app.buttons["Open Main Street 1 in Maps"].firstMatch.waitForExistence(timeout: 5))
        capture("41-timeline-location")
        openEditor(of: "Dentist", in: app)
        let remove = app.buttons["Remove Location"].firstMatch
        scroll(to: remove, in: app)
        tapWhenStill(remove)
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Open Main Street 1 in Maps"].firstMatch.waitForNonExistence(timeout: 5))
    }

    #if os(iOS)
    func testTaskKeepsItsPhotos() {
        let app = launchEmpty()
        addTask("Fix bike", in: app) {
            let choose = app.buttons["choosePhotos"].firstMatch
            self.scroll(to: choose, in: app)
            self.tapWhenStill(choose)
            // A new simulator has a few sample photos.
            // With the comma, because the app's own symbols are called "Photo On A Rectangle" and so on.
            let photos = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo,'"))
            XCTAssertTrue(photos.element(boundBy: 1).waitForExistence(timeout: 60), "The photo library did not open")
            // A note about privacy comes in above the photos, and moves them while they are tapped.
            let note = app.buttons["Close"].firstMatch
            if note.waitForExistence(timeout: 5) { self.tapWhenStill(note) }
            for index in 0..<2 {
                let photo = photos.element(boundBy: index)
                self.waitUntilStill(photo)
                // By place, because the picker is a process of its own and its photos don't always count as tappable.
                photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            // "Add" or "Done", depending on the system's version.
            let add = app.buttons.matching(NSPredicate(format: "label IN {'Add', 'Done'} AND enabled == true"))
            self.tapWhenStill(add.firstMatch)
            let second = app.buttons["Remove photo 2"].firstMatch
            XCTAssertTrue(second.waitForExistence(timeout: 30))
            XCTAssertTrue(second.isHittable, "The form jumped away from the photos")
            self.capture("42-editor-photos")
        }
        XCTAssertTrue(app.buttons["Photo 2 of 2"].firstMatch.waitForExistence(timeout: 5))
        capture("43-timeline-photos")

        app.terminate()
        app.launchArguments = []
        app.launch()
        let first = app.buttons["Photo 1 of 2"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 20))
        tapWhenStill(first)
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(app.staticTexts["1 of 2"].firstMatch.waitForExistence(timeout: 10), "The photo did not open")
        waitUntilStill(close)
        capture("44-photo-open")
        app.images["Photo 1 of 2"].firstMatch.swipeLeft()
        XCTAssertTrue(app.staticTexts["2 of 2"].firstMatch.waitForExistence(timeout: 5), "The next photo did not come")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 10), "The photo did not close")

        openEditor(of: "Fix bike", in: app)
        let remove = app.buttons["Remove photo 1"].firstMatch
        scroll(to: remove, in: app)
        tapWhenStill(remove)
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Photo 1 of 1"].firstMatch.waitForExistence(timeout: 5))
    }
    #endif

    func testSavedTaskCanBeUsedAgain() {
        let app = launchEmpty()
        addTask("Water plants", in: app) {
            let keep = app.switches["Save for later use"].firstMatch
            self.scroll(to: keep, in: app)
            self.turnOn(keep)
        }
        app.buttons["addButton"].firstMatch.tap()
        tapWhenStill(app.buttons["Use Water plants"].firstMatch)
        capture("30-saved-tasks")
        tapWhenStill(app.buttons["Save"].firstMatch)
        let cards = app.buttons.matching(identifier: "Mark Water plants as done")
        let two = expectation(for: NSPredicate(format: "count == 2"), evaluatedWith: cards)
        wait(for: [two], timeout: 10)
    }

    func testSleepRoutinesShowOnTheDay() {
        let app = launchEmpty()
        openFeature("sleep", in: app)
        capture("31-sleep")
        for routine in ["Start up", "Wind down"] {
            let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", routine)).firstMatch
            scroll(to: picker, in: app)
            tapWhenStill(picker)
            tapWhenStill(app.buttons["30m"].firstMatch)
        }
        capture("32-sleep-routines")
        // A second schedule can be saved without a name.
        let add = app.buttons["Add Schedule for Other Days"].firstMatch
        scroll(to: add, in: app)
        tapWhenStill(add)
        tapWhenStill(app.buttons["Save"].firstMatch)
        XCTAssertTrue(app.buttons["Save"].firstMatch.waitForNonExistence(timeout: 5))
        capture("33-sleep-schedules")
        closeFeature(in: app)
        // The new schedule is for the weekend, so only a weekday surely has the routines.
        select(nextWeekday(), in: app)
        openTab("To Do", in: app)
        XCTAssertTrue(app.buttons["Mark Start up as done"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Mark Wind down as done"].firstMatch.exists)
    }

    func testSearchFindsTasksRemindersAndPages() {
        let app = launchEmpty()
        addTask("Dentist", in: app)
        openTab("Reminders", in: app)
        let new = app.textFields["newReminder"].firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 10))
        new.tap()
        new.typeText("Ask dentist about food\n")
        XCTAssertTrue(app.buttons["Mark Ask dentist about food as done"].waitForExistence(timeout: 5))
        capture("reminders-with-search")

        tapWhenStill(app.buttons["searchButton"].firstMatch)
        let field = app.textFields["searchField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        capture("search-empty")
        field.tap()
        field.typeText("dent")
        let task = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Dentist' AND label CONTAINS 'Today'")).firstMatch
        let reminder = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ask dentist'")).firstMatch
        XCTAssertTrue(task.waitForExistence(timeout: 5))
        XCTAssertTrue(reminder.exists, "The reminder without a day was not found")
        capture("51-search")

        // What is found opens on top, and a change shows in the results.
        tapWhenStill(reminder)
        let title = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText(" please")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ask' AND label CONTAINS 'please'")).firstMatch
                .waitForExistence(timeout: 5)
        )

        tapWhenStill(app.buttons["Show the day of Dentist"].firstMatch)
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Mark Dentist as done"].firstMatch.waitForExistence(timeout: 5))
    }

    func testSearchFromTheMenuOpensAPage() {
        let app = launchEmpty()
        tapWhenStill(app.buttons["featuresButton"].firstMatch)
        let link = app.descendants(matching: .any)["searchLink"].firstMatch
        tapWhenStill(link)
        let field = app.textFields["searchField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("calor")
        let food = app.buttons["Food"].firstMatch
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        capture("search-pages")
        tapWhenStill(food)
        XCTAssertTrue(app.navigationBars["Food"].waitForExistence(timeout: 5))
        tapWhenStill(app.buttons["Done"].firstMatch)
        XCTAssertTrue(app.navigationBars["Food"].waitForNonExistence(timeout: 5))
        tapWhenStill(app.buttons["Clear"].firstMatch)
        field.typeText("zzz")
        XCTAssertTrue(app.staticTexts["Nothing found."].firstMatch.waitForExistence(timeout: 5))
    }

    func testOverlapIsShownBeforeSaving() {
        let app = launchEmpty()
        // On tomorrow, so that the end of today doesn't matter.
        select(Calendar.current.date(byAdding: .day, value: 1, to: Date())!, in: app)
        openTab("To Do", in: app)
        addTask("Dentist", in: app)
        addTask("Lunch", in: app)
        openEditor(of: "Dentist", in: app)
        let overlap = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Overlaps with Lunch'")).firstMatch
        XCTAssertFalse(overlap.exists, "New tasks go to free time")
        let longer = app.buttons["45m"].firstMatch
        scroll(to: longer, in: app)
        tapWhenStill(longer)
        XCTAssertTrue(overlap.waitForExistence(timeout: 5))
        capture("52-overlap")
        // The warning stays on the day, with ways out.
        tapWhenStill(app.buttons["Save"].firstMatch)
        let notice = app.buttons["clashNotice"].firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        capture("66-clash")
        tapWhenStill(notice)
        let move = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Move Lunch to'")).firstMatch
        XCTAssertTrue(move.waitForExistence(timeout: 5))
        capture("67-clash-ways-out")
        tapWhenStill(move)
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Mark Lunch as done"].firstMatch.waitForExistence(timeout: 5))
    }

    func testDailyTextsAreThereAndCanBeShortened() {
        let app = launchEmpty()
        let texts = app.buttons["quote"].firstMatch
        XCTAssertTrue(texts.waitForExistence(timeout: 5))
        capture("46-daily-texts")
        let height = texts.frame.height
        tapWhenStill(texts)
        let isShorter = expectation(for: NSPredicate { _, _ in
            MainActor.assumeIsolated { texts.frame.height < height }
        }, evaluatedWith: nil)
        wait(for: [isShorter], timeout: 5)
        capture("47-daily-texts-short")
    }

    func testDailyTextsCanBeRemovedEachOnItsOwn() {
        let app = launchEmpty()
        let quote = app.buttons["quote"].firstMatch
        let affirmation = app.buttons["affirmation"].firstMatch
        XCTAssertTrue(quote.waitForExistence(timeout: 5))
        XCTAssertTrue(affirmation.exists)
        tapWhenStill(app.buttons["remove-quote"].firstMatch)
        XCTAssertTrue(app.buttons["Remove Every Day"].firstMatch.waitForExistence(timeout: 5))
        capture("60-remove-quote")
        tapWhenStill(app.buttons["Remove Every Day"].firstMatch)
        XCTAssertTrue(quote.waitForNonExistence(timeout: 5))
        XCTAssertTrue(affirmation.exists, "The inspiration went with the quote")
        tapWhenStill(app.buttons["remove-affirmation"].firstMatch)
        tapWhenStill(app.buttons["Remove for Today"].firstMatch)
        XCTAssertTrue(affirmation.waitForNonExistence(timeout: 5))
        capture("61-no-daily-texts")
    }

    func testWindDownNoteIsKeptInTheJournal() {
        let app = launchEmpty()
        openFeature("sleep", in: app)
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Wind down'")).firstMatch
        scroll(to: picker, in: app)
        tapWhenStill(picker)
        tapWhenStill(app.buttons["30m"].firstMatch)
        closeFeature(in: app)
        let write = app.buttons["windDownNote"].firstMatch
        scroll(to: write, in: app)
        tapWhenStill(write)
        let text = app.descendants(matching: .any).matching(identifier: "journalText").firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.tap()
        text.typeText("A calm day")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Save"].firstMatch.waitForNonExistence(timeout: 5))
        let note = app.buttons.matching(NSPredicate(format: "label CONTAINS 'A calm day'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        capture("48-wind-down-note")
        XCTAssertFalse(app.buttons["All notes"].exists)
        // The earlier ones are in the journal.
        openFeature("journal", in: app)
        XCTAssertTrue(app.navigationBars["Journal"].waitForExistence(timeout: 5))
        XCTAssertTrue(note.waitForExistence(timeout: 5))
    }

    func testJournalEntryKeepsItsMoodAndQuestion() {
        let app = launchEmpty()
        openFeature("journal", in: app)
        tapWhenStill(app.buttons["New Entry"].firstMatch)
        let calm = app.buttons["mood-calm"].firstMatch
        tapWhenStill(calm)
        XCTAssertTrue(calm.isSelected)
        // It starts empty. A question is only there for who asks for one.
        XCTAssertFalse(app.buttons["Remove the question"].exists)
        let question = app.buttons["journalQuestion"].firstMatch
        // On an iPad the form is lower, so the row is made only after scrolling.
        scroll(to: question, in: app)
        tapWhenStill(question)
        capture("70-journal-entry")
        app.buttons["Save"].firstMatch.tap()
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS 'grateful' AND label CONTAINS 'Calm'")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "The entry has no question or no mood")
        capture("71-journal")
        #if os(iOS)
        // Edit and Delete are behind a swipe.
        XCTAssertFalse(app.buttons["Delete"].exists)
        entry.swipeLeft()
        tapWhenStill(app.buttons["Delete"].firstMatch)
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(entry.waitForNonExistence(timeout: 5), "The entry is still there")
        #endif
    }

    func testUnfinishedTaskMovesFromAPastDay() {
        let app = launchEmpty()
        select(Calendar.current.date(byAdding: .day, value: -1, to: Date())!, in: app)
        openTab("To Do", in: app)
        addTask("Morning run", in: app)
        // Reminders only has it when someone asks for that.
        openTab("Reminders", in: app)
        XCTAssertFalse(app.staticTexts["Not done on earlier days"].waitForExistence(timeout: 2))
        openTab("To Do", in: app)
        let move = app.buttons["moveMissed"].firstMatch
        waitUntilStill(move)
        capture("72-past-day")
        move.tap()
        tapWhenStill(app.buttons["Today"].firstMatch)
        XCTAssertTrue(move.waitForNonExistence(timeout: 5), "The task is still on the day that has passed")
        app.buttons["To Do"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark Morning run as done"].firstMatch.waitForExistence(timeout: 5))
    }

    func testWindDownActivityShowsOnTheDay() {
        let app = launchEmpty()
        openFeature("sleep", in: app)
        let add = app.buttons["addActivity-windDown"].firstMatch
        scroll(to: add, in: app)
        tapWhenStill(add)
        let name = app.textFields["activityName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Read a book")
        capture("49-activity")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Read a book"].firstMatch.waitForExistence(timeout: 5)
            || app.buttons.matching(NSPredicate(format: "label CONTAINS 'Read a book'")).firstMatch.exists)
        closeFeature(in: app)
        let mark = app.buttons["Mark Read a book as done"].firstMatch
        scroll(to: mark, in: app)
        tapWhenStill(mark)
        XCTAssertTrue(app.buttons["Mark Read a book as not done"].firstMatch.waitForExistence(timeout: 5))
        capture("50-activity-on-the-day")
    }

    func testWakeUpIconCanBeChanged() {
        let app = launchEmpty()
        let marker = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wake up'")).firstMatch
        capture("44-sleep-icons")
        tapWhenStill(marker)
        let icon = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wake up' AND label CONTAINS '☀️'")).firstMatch
        scroll(to: icon, in: app)
        tapWhenStill(icon)
        let search = app.textFields["emojiSearch"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("lobster")
        tapWhenStill(app.buttons["lobster"].firstMatch)
        let changed = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wake up' AND label CONTAINS '🦞'")).firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 5))
        tapWhenStill(app.buttons["Done"].firstMatch)
        XCTAssertTrue(changed.waitForNonExistence(timeout: 5))
        capture("45-wake-up-icon")
        // It is kept.
        tapWhenStill(marker)
        XCTAssertTrue(changed.waitForExistence(timeout: 5))
    }

    /// In the Calendar tab, because on iPad To Do has Apple's calendar, which names days differently.
    private func select(_ day: Date, in app: XCUIApplication) {
        openTab("Calendar", in: app)
        // A day that was opened before is still open.
        tapWhenStill(app.buttons["Month"].firstMatch)
        let cell = app.buttons[day.formatted(date: .complete, time: .omitted)].firstMatch
        if !cell.waitForExistence(timeout: 5) { scrollMonth(forward: true, in: app) }
        tapWhenStill(cell)
    }

    /// To the next or previous page of the calendar.
    private func turnCalendar(forward: Bool, in app: XCUIApplication) {
        tapWhenStill(app.buttons[forward ? "Next" : "Previous"].firstMatch)
    }

    /// Two or three weeks on or back in the month. A Mac has arrows for a whole month.
    private func scrollMonth(forward: Bool, in app: XCUIApplication) {
        #if os(macOS)
        app.buttons[forward ? "Next" : "Previous"].firstMatch.tap()
        #else
        let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        let high = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        (forward ? low : high).press(
            forDuration: 0.02, thenDragTo: forward ? high : low, withVelocity: .default, thenHoldForDuration: 0.2
        )
        #endif
    }

    private func nextWeekday() -> Date {
        (0..<7).lazy.map { Calendar.current.date(byAdding: .day, value: $0, to: Date())! }
            .first { !Calendar.current.isDateInWeekend($0) }!
    }

    func testAssistantPlansReminders() {
        let app = launchEmpty()
        openTab("Reminders", in: app)
        let field = app.textFields["newReminder"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Call the bank\n")
        // Late in the evening, today has no room left before bedtime.
        select(Calendar.current.date(byAdding: .day, value: 1, to: Date())!, in: app)
        openTab("AI", in: app)
        tapWhenStill(app.buttons["Plan my reminders"].firstMatch)
        let add = app.buttons["Add Call the bank"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        capture("8-assistant")
        tapWhenStill(add)
        XCTAssertTrue(add.waitForNonExistence(timeout: 5), "The suggestion was not added")
        openTab("To Do", in: app)
        XCTAssertTrue(app.buttons["Mark Call the bank as done"].waitForExistence(timeout: 5), "The added task is not on the day")
    }

    func testDeletingAllDataForgetsTheConversation() {
        let app = launchEmpty()
        openTab("AI", in: app)
        tapWhenStill(app.buttons["Plan my reminders"].firstMatch)
        let reply = app.staticTexts
            .matching(NSPredicate(format: "label BEGINSWITH 'There is nothing to plan'")).firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 5))

        openTab("To Do", in: app)
        openSettings(in: app)
        let delete = app.buttons["Delete All Data"].firstMatch
        scroll(to: delete, in: app)
        tapWhenStill(delete)
        tapWhenStill(app.buttons["Delete Everything"].firstMatch)
        closeFeature(in: app)
        // The app starts over, so the welcome screens come back.
        let start = app.buttons["Get started"].firstMatch
        if start.waitForExistence(timeout: 5) {
            tapWhenStill(start)
            tapWhenStill(app.buttons["Skip all"].firstMatch)
        }
        openTab("AI", in: app)
        XCTAssertTrue(app.buttons["Plan my reminders"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(reply.exists, "The conversation is still there")
    }

    func testRepeatingTaskIsDoneOneDayAtATime() {
        let app = launchEmpty()
        addTask("Stretch", in: app) {
            let repeats = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Repeat'")).firstMatch
            self.scroll(to: repeats, in: app)
            repeats.tap()
            app.buttons["Regularly"].firstMatch.tap()
        }
        app.buttons["Mark Stretch as done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark Stretch as not done"].waitForExistence(timeout: 5))

        openTab("Calendar", in: app)
        XCTAssertTrue(app.buttons["calendarTitle"].waitForExistence(timeout: 5))
        capture("6-calendar")
        let firstOfMonth = Calendar.current.dateInterval(of: .month, for: Date())!.start
        XCTAssertTrue(app.buttons[firstOfMonth.formatted(date: .complete, time: .omitted)].exists)
        scrollMonth(forward: true, in: app)
        capture("7-next-month")
        tapWhenStill(app.buttons["List"].firstMatch)
        XCTAssertTrue(app.buttons["Mark Stretch as done"].firstMatch.waitForExistence(timeout: 5))
    }

    func testRepeatsAfterItIsDoneAndEditsOneDay() {
        let app = launchEmpty()
        func pickRepeat(_ name: String) {
            let repeats = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Repeat'")).firstMatch
            scroll(to: repeats, in: app)
            repeats.tap()
            app.buttons[name].firstMatch.tap()
        }
        addTask("Plants", in: app) {
            pickRepeat("Regularly")
            XCTAssertTrue(app.staticTexts["Every day"].waitForExistence(timeout: 5))
            #if os(iOS)
            let count = app.pickerWheels.element(boundBy: 0), unit = app.pickerWheels.element(boundBy: 1)
            self.scroll(to: unit, in: app)
            count.adjust(toPickerWheelValue: "3")
            unit.adjust(toPickerWheelValue: "months")
            XCTAssertTrue(app.staticTexts["Every 3 months"].waitForExistence(timeout: 5))
            self.capture("20-repeat-3-months")
            unit.adjust(toPickerWheelValue: "days")
            #endif
            pickRepeat("After it's done")
            #if os(iOS)
            XCTAssertTrue(app.staticTexts["3 days after it's done"].waitForExistence(timeout: 5))
            #endif
            let end = app.switches["End date"].firstMatch
            self.scroll(to: end, in: app)
            self.capture("20-repeat-after-done")
        }
        let card = app.buttons["Mark Plants as done"].firstMatch
        card.tap()
        XCTAssertTrue(app.buttons["Mark Plants as not done"].waitForExistence(timeout: 5))
        func day(_ count: Int) -> Date { Calendar.current.date(byAdding: .day, value: count, to: Date())! }
        select(day(3), in: app)
        openTab("To Do", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5), "The next time is not three days later")

        // One day gets another title, and the days after it keep the old one.
        #if os(iOS)
        waitUntilStill(card)
        card.swipeLeft()
        tapWhenStill(app.buttons["Edit Plants"].firstMatch)
        let field = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("X")
        app.buttons["Save"].firstMatch.tap()
        let onlyThisDay = app.buttons["This Day Only"].firstMatch
        XCTAssertTrue(onlyThisDay.waitForExistence(timeout: 5))
        capture("21-edit-one-day")
        onlyThisDay.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 10))
        XCTAssertTrue(card.waitForNonExistence(timeout: 5))
        select(day(6), in: app)
        openTab("To Do", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5), "The other days changed too")
        #endif
    }

    #if os(iOS)
    func testTaskCanBeDraggedToAnotherTime() {
        let app = launchEmpty()
        addTask("Write plan", in: app)
        let card = app.buttons["Mark Write plan as done"].firstMatch
        // Late in the evening a new task is at the bottom, behind the bar.
        if card.frame.maxY > app.buttons["addButton"].firstMatch.frame.minY { app.swipeUp() }
        let before = card.value as? String
        // Up and to the side, which must not open another tab.
        drag(card, by: CGVector(dx: 60, dy: -150))
        XCTAssertTrue(waitForValue(of: card, toDifferFrom: before), "The task kept its old time")
        XCTAssertTrue(app.buttons["To Do"].firstMatch.isSelected)
        capture("17-dragged")
        let after = card.value as? String

        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertEqual(card.value as? String, after)

        // Without a rest at the end. The way before the system reports the drag counts too.
        waitUntilStill(card)
        let from = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let way = card.frame.midY < 420 ? 60.0 : -60.0
        from.press(
            forDuration: 1.5, thenDragTo: from.withOffset(CGVector(dx: 0, dy: way)), withVelocity: .default,
            thenHoldForDuration: 0.5
        )
        XCTAssertTrue(waitForValue(of: card, toDifferFrom: after), "A short drag did nothing")
        let short = card.value as? String

        // And once more, because a second drag of the same card starts in another way.
        waitUntilStill(card)
        drag(card, by: CGVector(dx: 0, dy: -way))
        XCTAssertTrue(waitForValue(of: card, toDifferFrom: short), "The second drag did nothing")
        let last = card.value as? String

        // Holding the card and letting go changes nothing, and swiping it to the left shows its buttons.
        card.press(forDuration: 1.2)
        XCTAssertEqual(card.value as? String, last)
        XCTAssertFalse(app.buttons["Edit Write plan"].exists)
        card.swipeLeft()
        XCTAssertTrue(app.buttons["Edit Write plan"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["To Do"].firstMatch.isSelected, "The swipe opened another tab")
        capture("18-swiped")
        card.swipeRight()
        XCTAssertTrue(app.buttons["Edit Write plan"].waitForNonExistence(timeout: 5))
        // To the right it goes to the day before, like everywhere else on the page.
        XCTAssertFalse(app.buttons["backToToday"].exists, "Closing the card turned the page")
        card.swipeRight()
        let back = app.buttons["backToToday"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Edit Write plan"].exists)
        tapWhenStill(back)
        waitUntilStill(card)
        card.swipeLeft()
        tapWhenStill(app.buttons["Delete Write plan"].firstMatch)
        XCTAssertTrue(card.waitForNonExistence(timeout: 5))
    }

    #if os(iOS)
    func testUndoBringsBackWhatWasDeleted() {
        // Long enough for a slow simulator.
        let app = launchEmpty(arguments: ["-undoSeconds", "600"])
        addTask("Write plan", in: app)
        let card = app.buttons["Mark Write plan as done"].firstMatch
        scroll(to: card, in: app)
        card.swipeLeft()
        tapWhenStill(app.buttons["Delete Write plan"].firstMatch)
        XCTAssertTrue(card.waitForNonExistence(timeout: 5))
        capture("19-undo")
        tapUndo(in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5), "The task did not come back")
        XCTAssertTrue(app.buttons["undoDelete"].waitForNonExistence(timeout: 5))

        // Also in a sheet, which covers the bar of the page below it.
        openFeature("water", in: app)
        tapWhenStill(app.buttons["Add 250 ml"].firstMatch)
        let remove = app.buttons["Remove"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        scroll(to: remove, in: app)
        tapWhenStill(remove)
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5))
        capture("19-undo-in-sheet")
        tapUndo(in: app)
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "The drink did not come back")
    }

    /// On iPad, the bar of the page below a sheet is still there as well.
    private func tapUndo(in app: XCUIApplication) {
        let all = app.buttons.matching(identifier: "undoDelete")
        XCTAssertTrue(all.firstMatch.waitForExistence(timeout: 5), "There is no Undo")
        let front = all.allElementsBoundByIndex.last { $0.isHittable }
        XCTAssertNotNil(front, "Undo can't be tapped")
        if let front { tapWhenStill(front) }
    }
    #endif

    func testRepeatingTaskAsksWhichDaysToMove() {
        let app = launchEmpty()
        addTask("Stretch", in: app) {
            let repeats = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Repeat'")).firstMatch
            self.scroll(to: repeats, in: app)
            repeats.tap()
            app.buttons["Regularly"].firstMatch.tap()
        }
        let card = app.buttons["Mark Stretch as done"].firstMatch
        let before = card.value as? String
        drag(card, by: CGVector(dx: 0, dy: -150))
        let onlyToday = app.buttons["This Day Only"].firstMatch
        // A busy simulator sometimes misses the hold that picks the card up. Then nothing has moved yet.
        if !onlyToday.waitForExistence(timeout: 5), card.value as? String == before {
            drag(card, by: CGVector(dx: 0, dy: -150))
        }
        XCTAssertTrue(onlyToday.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["All Days"].exists)
        capture("19-move-repeating")
        onlyToday.tap()
        XCTAssertTrue(waitForValue(of: card, toDifferFrom: before), "Today kept its old time")
        XCTAssertEqual(app.buttons.matching(identifier: "Mark Stretch as done").count, 1)

        select(Calendar.current.date(byAdding: .day, value: 1, to: Date())!, in: app)
        openTab("To Do", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertEqual(card.value as? String, before, "Tomorrow moved too")
    }

    private func drag(_ element: XCUIElement, by distance: CGVector) {
        // The page can still be moving after a task was added, and then the hold starts next to the card.
        waitUntilStill(element)
        let from = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        // Just after midnight a new task is at the top of the day, with only the header above it.
        var distance = distance
        if element.frame.midY < 420 { distance.dy = abs(distance.dy) }
        // Long enough for a slow simulator to lift the card before it moves, and to follow it before it drops.
        from.press(forDuration: 2, thenDragTo: from.withOffset(distance), withVelocity: .slow, thenHoldForDuration: 1.5)
    }

    private func waitForValue(of element: XCUIElement, toDifferFrom old: String?) -> Bool {
        let changed = expectation(for: NSPredicate { object, _ in
            MainActor.assumeIsolated {
                guard let element = object as? XCUIElement, element.exists else { return false }
                return element.value as? String != old
            }
        }, evaluatedWith: element)
        return XCTWaiter.wait(for: [changed], timeout: 5) == .completed
    }
    #endif

    func testTrackersShowUpOnTheDay() {
        let app = launchEmpty()
        openFeature("medication", in: app)
        app.buttons["Add Medication"].firstMatch.tap()
        let name = app.descendants(matching: .any)["medicationName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Vitamin D")
        // Early in the morning the dose of 8:00 still has to come, so there is nothing to ask.
        let taken = app.switches["Already taken today"].firstMatch
        // On an iPad it is behind the keyboard, and does not exist until the form scrolls.
        scroll(to: taken, in: app)
        if taken.exists {
            XCTAssertEqual(taken.value as? String, "1", "New medication should start as taken")
            turnOn(taken)
            XCTAssertEqual(taken.value as? String, "0")
        }
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.switches.matching(NSPredicate(format: "label CONTAINS 'Vitamin D'")).firstMatch
            .waitForExistence(timeout: 5))
        capture("10-medication")
        closeFeature(in: app)

        openFeature("water", in: app)
        app.buttons["Add 250 ml"].firstMatch.tap()
        capture("11-water")
        closeFeature(in: app)

        openFeature("work", in: app)
        app.buttons["Add Work Hours"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["blockName"].firstMatch.waitForExistence(timeout: 5))
        capture("12-work-editor")
        app.buttons["Save"].firstMatch.tap()
        capture("13-work")
        closeFeature(in: app)

        XCTAssertTrue(app.buttons["Water"].firstMatch.waitForExistence(timeout: 5))
        let dose = app.buttons["Mark Vitamin D as done"].firstMatch
        XCTAssertTrue(dose.waitForExistence(timeout: 5))
        capture("14-day-with-trackers")
        dose.tap()
        let undo = app.buttons["Mark Vitamin D as not done"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        // A light touch on the name must not take a dose back by itself. The check mark does.
        undo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -130, dy: 0)).tap()
        let notTaken = app.buttons["Not Taken"].firstMatch
        XCTAssertTrue(notTaken.waitForExistence(timeout: 5), "A tap on the card does nothing")
        XCTAssertFalse(dose.exists, "A tap on the card took the dose back without asking")
        notTaken.tap()
        XCTAssertTrue(dose.waitForExistence(timeout: 5))
        dose.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(dose.waitForExistence(timeout: 5))
        dose.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        capture("15-day-done")

        // Like a task, it opens after a swipe to the left.
        XCTAssertFalse(app.buttons["Edit Vitamin D"].exists)
        app.buttons["Vitamin D, done"].firstMatch.swipeLeft()
        let edit = app.buttons["Edit Vitamin D"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        capture("15-tracker-swiped")
        tapWhenStill(edit)
        XCTAssertTrue(app.navigationBars["Medication"].waitForExistence(timeout: 5))
    }

    func testAHabitIsMadeCountedAndKeepsAStreak() {
        let app = launchEmpty()
        app.buttons["featuresButton"].firstMatch.tap()
        let new = app.descendants(matching: .any)["newHabit"].firstMatch
        tapWhenStill(new)
        let name = app.descendants(matching: .any)["habitName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        capture("habit-1-new")
        tapWhenStill(app.buttons["📖 Read"].firstMatch)
        XCTAssertEqual(name.value as? String, "Read")
        capture("habit-2-idea")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))

        // A second one, only to tick off, with its own name.
        tapWhenStill(new)
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Stretch more\n")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()

        let read = app.buttons["Add 5 pages to Read"].firstMatch
        tapWhenStill(read)
        XCTAssertEqual(read.value as? String, "5 of 20 pages")
        tapWhenStill(app.buttons["Mark Stretch more as done"].firstMatch)
        XCTAssertTrue(app.buttons["Mark Stretch more as not done"].waitForExistence(timeout: 5))
        capture("habit-3-to-do")

        app.buttons["Open Stretch more"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["1 day"].firstMatch.waitForExistence(timeout: 5)
            || app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '1 day'")).firstMatch.exists)
        capture("habit-4-page")
        app.buttons["Done"].firstMatch.tap()

        for _ in 0..<3 { tapWhenStill(read) }
        XCTAssertTrue(app.buttons["Read, done"].waitForExistence(timeout: 5))
        openFeature("habits", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["habit-Read"].firstMatch.waitForExistence(timeout: 5))
        capture("habit-5-list")
        closeFeature(in: app)

        openTab("Reminders", in: app)
        tapWhenStill(app.buttons["searchButton"].firstMatch)
        let search = app.textFields["searchField"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("stretch")
        let found = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Stretch more'")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 5), "Search did not find the habit")
        capture("habit-6-search")
        tapWhenStill(found)
        XCTAssertTrue(app.navigationBars["Stretch more"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["Read, done"].waitForExistence(timeout: 20), "The habit is not kept")
    }

    func testLunchIsLoggedFromToDo() {
        let app = launchEmpty()
        openFeature("food", in: app)
        let calculate = app.buttons["Calculate My Goals"].firstMatch
        for _ in 0..<8 where !(calculate.exists && calculate.isHittable) { app.swipeUp() }
        calculate.tap()
        XCTAssertTrue(app.navigationBars["Goal Calculator"].waitForExistence(timeout: 5))
        capture("food-calculator")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Goal Calculator"].waitForNonExistence(timeout: 5))
        let lunch = app.switches["shows-lunch"].firstMatch
        for _ in 0..<8 where !(lunch.exists && lunch.isHittable) { app.swipeDown(velocity: .slow) }
        waitUntilStill(lunch)
        turnOn(lunch)
        capture("food-meal-times")
        closeFeature(in: app)

        let log = app.buttons["Log Lunch"].firstMatch
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        capture("food-lunch-on-to-do")
        tapWhenStill(log)
        let search = app.descendants(matching: .any)["foodSearch"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("banaan")
        capture("food-search")
        let banana = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Banana'")).firstMatch
        scroll(to: banana, in: app)
        banana.tap()
        let double = app.buttons["2 portions"].firstMatch
        XCTAssertTrue(double.waitForExistence(timeout: 5))
        double.tap()
        XCTAssertTrue(app.staticTexts["Calories, 214 kcal"].firstMatch.waitForExistence(timeout: 5))
        capture("food-amount")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Save"].firstMatch.waitForNonExistence(timeout: 5))
        capture("food-lunch-logged")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Lunch, logged"].firstMatch.waitForExistence(timeout: 5))
        capture("food-lunch-done")

        // The ring at the top opens the day's food.
        tapWhenStill(app.buttons["Food"].firstMatch)
        let summary = app.descendants(matching: .any)["calorieSummary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains("214 eaten"), "The summary says '\(summary.label)'")
        capture("food-summary")
        app.buttons["scanFood"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Barcode"].waitForExistence(timeout: 5))
    }

    func testDrinksAreKeptApartFromFood() {
        let app = launchEmpty()
        openFeature("food", in: app)
        let add = app.buttons["Add a drink"].firstMatch
        for _ in 0..<8 where !(add.exists && add.isHittable) { app.swipeUp() }
        tapWhenStill(add)
        XCTAssertTrue(app.navigationBars["Drinks"].waitForExistence(timeout: 5))
        let search = app.descendants(matching: .any)["foodSearch"].firstMatch
        search.tap()
        search.typeText("appel")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apple juice'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apple pie'")).firstMatch.exists)
        let juice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apple juice'")).firstMatch
        scroll(to: juice, in: app)
        juice.tap()
        XCTAssertTrue(app.staticTexts["Calories, 92 kcal"].firstMatch.waitForExistence(timeout: 5))
        capture("drink-amount")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Save"].firstMatch.waitForNonExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
        let total = app.staticTexts.matching(NSPredicate(format: "label ==[c] '200 ml · 92 kcal'")).firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        capture("drinks-in-the-diary")
    }

    func testABreakAndLunchAreOneThing() {
        let app = launchEmpty()
        openFeature("food", in: app)
        let lunch = app.switches["shows-lunch"].firstMatch
        for _ in 0..<8 where !(lunch.exists && lunch.isHittable) { app.swipeUp() }
        turnOn(lunch)
        closeFeature(in: app)
        openFeature("work", in: app)
        app.buttons["Add Work Hours"].firstMatch.tap()
        let addBreak = app.buttons["Add Break"].firstMatch
        for _ in 0..<8 where !(addBreak.exists && addBreak.isHittable) { app.swipeUp() }
        tapWhenStill(addBreak)
        app.buttons["Save"].firstMatch.tap()
        closeFeature(in: app)
        // Work is on weekdays only.
        select(nextWeekday(), in: app)
        openTab("To Do", in: app)

        let pause = app.buttons["Mark Lunch break as done"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 5), "Lunch is not in the break")
        scroll(to: pause, in: app)
        XCTAssertFalse(app.buttons["Mark Break as done"].exists)
        let log = app.buttons.matching(NSPredicate(format: "label == 'Log Lunch'"))
        XCTAssertEqual(log.count, 1, "Lunch is there twice")
        capture("food-lunch-break")
        tapWhenStill(log.firstMatch)
        XCTAssertTrue(app.descendants(matching: .any)["foodSearch"].firstMatch.waitForExistence(timeout: 5))
        let banana = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Banana'")).firstMatch
        scroll(to: banana, in: app)
        banana.tap()
        tapWhenStill(app.buttons["Save"].firstMatch)
        XCTAssertTrue(app.buttons["Save"].firstMatch.waitForNonExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Lunch break, logged"].firstMatch.waitForExistence(timeout: 5))
        capture("food-lunch-break-logged")
        for _ in 0..<4 { app.swipeDown() }
        // Food is a ring like water and steps. Holding it goes straight to the log.
        let food = app.buttons["Food"].firstMatch
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        capture("food-ring")
        waitUntilStill(food)
        food.press(forDuration: 1.2)
        tapWhenStill(app.buttons["Log Food"].firstMatch)
        XCTAssertTrue(app.descendants(matching: .any)["foodSearch"].firstMatch.waitForExistence(timeout: 5))
    }

    func testASavedMealIsLoggedWithOneTap() {
        let app = launchEmpty()
        openFeature("food", in: app)
        // On iPad the meals are below the edge of the window.
        let breakfast = app.buttons["Add Breakfast"].firstMatch
        scroll(to: breakfast, in: app)
        tapWhenStill(breakfast)
        for food in ["Banana", "Apple"] {
            let search = app.descendants(matching: .any)["foodSearch"].firstMatch
            for _ in 0..<6 where !(search.exists && search.isHittable) { app.swipeDown() }
            tapWhenStill(search)
            if food == "Apple" { search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6)) }
            search.typeText(food)
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH 'kcal' AND NOT label CONTAINS 'protein'", food)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            scroll(to: row, in: app)
            row.tap()
            tapWhenStill(app.buttons["Save"].firstMatch)
            XCTAssertTrue(app.buttons["Save"].firstMatch.waitForNonExistence(timeout: 5))
        }
        let save = app.buttons["Save as a Meal"].firstMatch
        for _ in 0..<6 where !(save.exists && save.isHittable) { app.swipeDown() }
        tapWhenStill(save)
        let name = app.descendants(matching: .any)["savedMealName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Usual fruit")
        capture("saved-meal")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Save"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(save.waitForNonExistence(timeout: 5), "It can be saved again")
        app.buttons["Done"].firstMatch.tap()
        let next = app.buttons["Next day"].firstMatch
        // It waits first: right after the window closes, the place of the button can't be told yet.
        for _ in 0..<6 where !(next.waitForExistence(timeout: 2) && next.isHittable) { app.swipeDown() }
        tapWhenStill(next)
        let usual = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Usual fruit'")).firstMatch
        XCTAssertTrue(usual.waitForExistence(timeout: 5))
        scroll(to: usual, in: app)
        capture("saved-meal-offered")
        usual.tap()
        // It is logged above the button, which can be out of sight.
        let banana = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Banana'")).firstMatch
        for _ in 0..<4 where !banana.waitForExistence(timeout: 2) { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(banana.exists)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apple'")).firstMatch.exists)
        XCTAssertFalse(usual.exists, "The meal is offered again after it was logged")
    }

    func testScannedFoodIsLoggedOnlyWhenTicked() {
        let app = launchEmpty(arguments: ["-sampleFoodScan"])
        openFeature("food", in: app)
        tapWhenStill(app.buttons["Scan Food With a Photo"].firstMatch)
        let banana = app.buttons.matching(NSPredicate(format: "label == 'Banana, 107 kcal'")).firstMatch
        XCTAssertTrue(banana.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Add"].firstMatch.isEnabled, "Something is ticked before the person did")
        tapWhenStill(banana)
        XCTAssertTrue(banana.isSelected)
        waitUntilStill(app.buttons["2 portions"].firstMatch)
        capture("food-scan")
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Scan Food"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Total, 107 kcal"].firstMatch.waitForExistence(timeout: 5))
        capture("food-scan-logged")
    }

    #if os(iOS)
    func testSwipeMovesBetweenTabs() {
        let app = launchEmpty()
        openTab("Reminders", in: app)
        waitUntilStill(app.textFields["newReminder"].firstMatch)
        app.swipeLeft()
        XCTAssertTrue(app.buttons["featuresButton"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["To Do"].firstMatch.isSelected)
        XCTAssertFalse(app.buttons["Reminders"].firstMatch.isSelected, "Two tabs are selected")
        capture("16-swiped-to-to-do")
    }

    func testSwipeOnToDoGoesToTheNextDay() {
        let app = launchEmpty()
        addTask("Morning run", in: app)
        let run = app.buttons["Mark Morning run as done"].firstMatch
        let quote = app.buttons["quote"].firstMatch
        XCTAssertTrue(quote.exists)
        waitUntilStill(run)
        swipeDay(to: 0.5, from: 0.9, in: app)
        XCTAssertTrue(run.waitForNonExistence(timeout: 5), "The swipe stayed on today")
        XCTAssertFalse(quote.exists)
        XCTAssertTrue(app.buttons["To Do"].firstMatch.isSelected, "The swipe opened another tab")
        capture("17-next-day")
        swipeDay(to: 0.9, from: 0.5, in: app)
        XCTAssertTrue(run.waitForExistence(timeout: 5), "The swipe did not go back to today")
        XCTAssertTrue(app.buttons["To Do"].firstMatch.isSelected)
        // A day further away.
        select(Calendar.current.date(byAdding: .day, value: 3, to: Date())!, in: app)
        openTab("To Do", in: app)
        XCTAssertTrue(run.waitForNonExistence(timeout: 5))
        app.buttons["To Do"].firstMatch.tap()
        XCTAssertTrue(run.waitForExistence(timeout: 5))
    }

    /// On an iPad, the month takes the left part of the screen. A swipe there turns the month instead.
    private func swipeDay(to end: Double, from start: Double, in app: XCUIApplication) {
        // Over the row for waking up, because on a card a swipe shows its buttons, and cards are at any other height.
        let wakeUp = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wake up'")).firstMatch
        let height = wakeUp.exists ? wakeUp.frame.midY / app.frame.height : 0.5
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: start, dy: height))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: end, dy: height))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: 0)
    }

    func testKindWordsFollowATickWhenTurnedOn() {
        let app = launchEmpty()
        addTask("Morning run", in: app)
        let words = app.buttons["kindWords"].firstMatch
        tapWhenStill(app.buttons["Mark Morning run as done"].firstMatch)
        XCTAssertFalse(words.waitForExistence(timeout: 2), "They are off until someone turns them on")
        openSettings(in: app)
        let toggle = app.switches["Kind words when you finish something"].firstMatch
        scroll(to: toggle, in: app)
        turnOn(toggle)
        closeFeature(in: app)
        tapWhenStill(app.buttons["Mark Morning run as not done"].firstMatch)
        app.buttons["Mark Morning run as done"].firstMatch.tap()
        XCTAssertTrue(words.waitForExistence(timeout: 5))
        capture("62-kind-words")
        XCTAssertTrue(words.waitForNonExistence(timeout: 10), "They stay on screen")
    }

    func testTheDayOpensAtTheCurrentTime() {
        let app = launchEmpty(arguments: ["-opensAtNow"])
        // On an empty day it is in sight anyway.
        openFeature("work", in: app)
        app.buttons["Add Work Hours"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["blockName"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Save"].firstMatch.tap()
        closeFeature(in: app)
        for title in ["One", "Two", "Three", "Four"] { addTask(title, in: app) }
        app.terminate()
        app.launchArguments = []
        app.launch()
        let now = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Now '")).firstMatch
        XCTAssertTrue(now.waitForExistence(timeout: 5))
        waitUntilStill(now)
        XCTAssertLessThan(now.frame.maxY, app.buttons["addButton"].firstMatch.frame.minY, "The current time is out of sight")
        XCTAssertGreaterThan(now.frame.minY, 0)
        capture("63-opened-at-now")
    }
    #endif

    /// Signs in to the sample mail server inside the app, so no real account is needed.
    func testEventsFromEmailAreOnlyAddedWhenAsked() {
        let app = launchEmpty(arguments: ["-sampleMail"])
        app.buttons["featuresButton"].firstMatch.tap()
        let link = app.buttons["Events from Email"].firstMatch
        scroll(to: link, in: app)
        link.tap()
        XCTAssertTrue(app.buttons["connect-gmail"].firstMatch.waitForExistence(timeout: 5))
        capture("16-email-providers")
        app.buttons["connect-gmail"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Make an App Password"].firstMatch.waitForExistence(timeout: 5))
        capture("16-email-gmail")
        app.buttons["Cancel"].firstMatch.tap()
        let other = app.buttons["connect-other"].firstMatch
        scroll(to: other, in: app)
        tapWhenStill(other)

        let address = app.textFields["mailAddress"].firstMatch
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        address.tap()
        address.typeText("sample@example.com")
        let password = app.secureTextFields["mailPassword"].firstMatch
        password.tap()
        password.typeText("wrong")
        app.buttons["Connect"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["The mail server did not accept this address and password."]
            .waitForExistence(timeout: 5))
        capture("16-email-refused")
        password.tap()
        // A secure field starts over when it is edited again. Deleting covers the case where it does not.
        password.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5) + "sample")
        app.buttons["Connect"].firstMatch.tap()
        // iOS can still offer to save the password, on top of the app.
        let notNow = app.buttons["Not Now"].firstMatch
        if notNow.waitForExistence(timeout: 10) { notNow.tap() }

        let add = app.buttons["Add Project kickoff"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Microsoft Teams"].firstMatch.waitForExistence(timeout: 15))
        capture("17-email-suggestions")
        add.tap()
        XCTAssertTrue(add.waitForNonExistence(timeout: 5))
        let dismiss = app.buttons["Dismiss Bistro Example"].firstMatch
        scroll(to: dismiss, in: app)
        dismiss.tap()
        XCTAssertTrue(dismiss.waitForNonExistence(timeout: 5))
        closeFeature(in: app)

        openTab("Calendar", in: app)
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        let day = app.buttons[tomorrow.formatted(date: .complete, time: .omitted)].firstMatch
        if !day.waitForExistence(timeout: 5) { scrollMonth(forward: true, in: app) }
        tapWhenStill(day)
        tapWhenStill(app.buttons["List"].firstMatch)
        let task = app.buttons["Mark Project kickoff as done"].firstMatch
        XCTAssertTrue(task.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Mark Bistro Example as done"].exists)
        capture("18-email-event-in-calendar")
    }

    #if os(iOS)
    /// The title, the row of days and the page must end on the same day, however fast someone goes.
    func testRowOfDaysStaysWithThePage() throws {
        let app = launchEmpty()
        try XCTSkipUnless(app.buttons["Next week"].firstMatch.exists, "This screen has no row of days")
        let title = app.descendants(matching: .any)["dayTitle"].firstMatch
        let picked = app.buttons.matching(identifier: "day").matching(NSPredicate(format: "isSelected == true")).firstMatch
        func check(_ step: String) {
            Thread.sleep(forTimeInterval: 2)
            XCTAssertTrue(picked.exists, "\(step): the picked day is out of sight")
            XCTAssertEqual(picked.frame.midX, app.frame.midX, accuracy: 8, "\(step): the picked day is not in the middle")
            // "Wednesday, December 23, 2026" has the number that the title has too.
            let number = picked.label.split(whereSeparator: { !$0.isNumber }).first.map(String.init) ?? "?"
            XCTAssertTrue(
                title.label.split(whereSeparator: { !$0.isNumber }).map(String.init).contains(number),
                "\(step): the title is \(title.label), the row is on \(picked.label)"
            )
            capture("54-\(step)")
        }
        app.buttons["Previous week"].firstMatch.tap()
        swipeDay(to: 0.9, from: 0.5, in: app)
        check("week and swipe")
        swipeDay(to: 0.9, from: 0.4, in: app)
        swipeDay(to: 0.9, from: 0.4, in: app)
        swipeDay(to: 0.3, from: 0.9, in: app)
        check("back and forth")
        picked.swipeLeft(velocity: .fast)
        swipeDay(to: 0.9, from: 0.4, in: app)
        check("row and page")
        swipeDay(to: 0.3, from: 0.9, in: app)
        app.buttons["Next week"].firstMatch.tap()
        check("page and arrow")
        swipeDay(to: 0.3, from: 0.9, in: app)
        openTab("Calendar", in: app)
        openTab("To Do", in: app)
        check("swipe and tab")
    }

    func testDaysTurnLikeAWheelAndTheTabGoesBackToToday() throws {
        let app = launchEmpty()
        // The title above the row has the same date.
        func cell(_ date: Date) -> XCUIElement {
            app.buttons.matching(identifier: "day")
                .matching(NSPredicate(format: "label == %@", date.formatted(date: .complete, time: .omitted))).firstMatch
        }
        let today = cell(Date())
        // An iPad shows a month instead.
        try XCTSkipUnless(app.buttons["Next week"].firstMatch.exists, "This screen has no row of days")
        XCTAssertTrue(today.waitForExistence(timeout: 5), "Today is not in the row")
        XCTAssertTrue(today.isSelected, "Today is not the picked day")
        let value = today.value as? String ?? ""
        XCTAssertTrue(value.contains("Today"), "Today is not marked, its value is '\(value)'")
        let title = app.descendants(matching: .any)["dayTitle"].firstMatch
        let start = title.label
        today.swipeLeft()
        XCTAssertTrue(app.buttons["To Do"].firstMatch.isSelected, "The swipe opened another tab")
        let moved = expectation(for: NSPredicate(format: "label != %@", start), evaluatedWith: title)
        wait(for: [moved], timeout: 5)
        let back = app.buttons["backToToday"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "There is no button to go back to today")
        capture("53-other-day")
        app.buttons["To Do"].firstMatch.tap()
        let returned = expectation(for: NSPredicate(format: "label == %@", start), evaluatedWith: title)
        wait(for: [returned], timeout: 5)
        XCTAssertTrue(today.waitForExistence(timeout: 5), "Today is out of sight")
        XCTAssertTrue(today.isSelected, "The tab did not pick today")
        app.buttons["Next week"].firstMatch.tap()
        let nextWeek = Calendar.current.date(byAdding: .day, value: 7, to: Date())!
        let day = cell(nextWeek)
        XCTAssertTrue(day.waitForExistence(timeout: 5), "The arrow does not reach next week")
        XCTAssertTrue(day.isSelected, "Next week is not picked")
        tapWhenStill(back)
        let isBack = expectation(for: NSPredicate(format: "label == %@", start), evaluatedWith: title)
        wait(for: [isBack], timeout: 5)
        XCTAssertTrue(back.waitForNonExistence(timeout: 5), "The button is still there on today")
    }
    #endif

    func testAddButtonFollowsThePage() {
        let app = launchEmpty()
        let add = app.buttons["addButton"].firstMatch
        XCTAssertEqual(add.label, "Add task")
        openTab("Calendar", in: app)
        XCTAssertEqual(add.label, "Add event")
        add.tap()
        XCTAssertTrue(app.navigationBars["New Event"].waitForExistence(timeout: 5))
        let field = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Concert")
        capture("54-new-event")
        app.buttons["Save"].firstMatch.tap()
        tapWhenStill(app.buttons["List"].firstMatch)
        XCTAssertTrue(app.buttons["Mark Concert as done"].firstMatch.waitForExistence(timeout: 5))
        openTab("Reminders", in: app)
        XCTAssertEqual(add.label, "Add reminder")
        add.tap()
        XCTAssertTrue(app.navigationBars["New Reminder"].waitForExistence(timeout: 5))
    }

    func testImportantRemindersCanBeFiltered() {
        let app = launchEmpty()
        openTab("Reminders", in: app)
        let field = app.textFields["newReminder"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Buy milk\n")
        XCTAssertTrue(app.buttons["Mark Buy milk as done"].waitForExistence(timeout: 5))
        app.buttons["flagNewReminder"].firstMatch.tap()
        field.tap()
        field.typeText("Pay rent\n")
        XCTAssertTrue(app.buttons["Mark Pay rent as done"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["flagNewReminder"].firstMatch.isSelected)
        // While the question still slides in, a tap next to it does nothing.
        waitUntilStill(app.buttons.matching(tomorrowChoice).firstMatch)
        capture("57-priority-reminder")
        // As a popover, the question has no button to say no. A tap next to it does the same.
        // It lands below the status bar, because the Dynamic Island keeps taps for itself.
        let no = app.buttons["No Reminder"].firstMatch
        if no.exists { no.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.1)).tap() }
        XCTAssertTrue(app.buttons.matching(tomorrowChoice).firstMatch.waitForNonExistence(timeout: 5))
        capture("55-reminders-flag")

        tapWhenStill(app.buttons["filter-important"].firstMatch)
        XCTAssertTrue(app.buttons["Mark Buy milk as done"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Mark Pay rent as done"].exists)
        capture("56-reminders-important")
        tapWhenStill(app.buttons["filter-other"].firstMatch)
        XCTAssertTrue(app.buttons["Mark Pay rent as done"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Mark Buy milk as done"].exists)
    }

    private var tomorrowChoice: NSPredicate { NSPredicate(format: "label BEGINSWITH 'Tomorrow at'") }

    func testRemindersCanBeGrouped() {
        let app = launchEmpty()
        openTab("Reminders", in: app)
        let field = app.textFields["newReminder"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Buy milk\n")
        XCTAssertTrue(app.buttons["Mark Buy milk as done"].waitForExistence(timeout: 5))
        let new = app.buttons["newGroup"].firstMatch
        // On a small iPhone it is past the edge of the row.
        if !new.isHittable { app.buttons["filter-important"].firstMatch.swipeLeft() }
        tapWhenStill(new)
        let name = app.textFields["calendarName"].firstMatch
        tapWhenStill(name)
        name.typeText("Family")
        app.buttons["Save"].firstMatch.tap()
        let group = app.buttons["filter-group"].firstMatch
        XCTAssertTrue(group.waitForExistence(timeout: 5))
        tapWhenStill(group)
        XCTAssertTrue(app.buttons["Mark Buy milk as done"].waitForNonExistence(timeout: 5))
        field.tap()
        field.typeText("Call grandma\n")
        XCTAssertTrue(app.buttons["Mark Call grandma as done"].waitForExistence(timeout: 5))
        capture("64-reminder-group")
        let all = app.buttons["filter-all"].firstMatch
        if !all.isHittable { group.swipeRight() }
        tapWhenStill(all)
        XCTAssertTrue(app.buttons["Mark Buy milk as done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Mark Call grandma as done"].exists)
        capture("65-reminders-by-group")
    }

    func testFlaggedReminderCanBePlannedRightAway() {
        let app = launchEmpty()
        openTab("Reminders", in: app)
        let field = app.textFields["newReminder"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        app.buttons["flagNewReminder"].firstMatch.tap()
        field.tap()
        field.typeText("Pay rent\n")
        let tomorrow = app.buttons.matching(tomorrowChoice).firstMatch
        XCTAssertTrue(tomorrow.waitForExistence(timeout: 5), "Nothing offered a reminder")
        tapWhenStill(tomorrow)
        let scheduled = app.buttons["Scheduled (1)"].firstMatch
        XCTAssertTrue(scheduled.waitForExistence(timeout: 5), "The reminder got no day")
        tapWhenStill(scheduled)
        XCTAssertTrue(app.buttons["Mark Pay rent as done"].waitForExistence(timeout: 5))
    }

    func testThingsAtTheSameTimeStandNextToEachOther() {
        let app = launchEmpty()
        // Both get the usual hours.
        for _ in 1...2 {
            openFeature("work", in: app)
            app.buttons["Add Work Hours"].firstMatch.tap()
            XCTAssertTrue(app.descendants(matching: .any)["blockName"].firstMatch.waitForExistence(timeout: 5))
            app.buttons["Save"].firstMatch.tap()
            closeFeature(in: app)
        }
        // Work is on weekdays only.
        select(nextWeekday(), in: app)
        openTab("To Do", in: app)
        let open = app.buttons.matching(NSPredicate(format: "label == 'Mark Work as done'"))
        XCTAssertTrue(open.firstMatch.waitForExistence(timeout: 5), "Work can't be ticked off")
        scroll(to: open.firstMatch, in: app)
        XCTAssertEqual(open.count, 2)
        let (first, second) = (open.element(boundBy: 0).frame, open.element(boundBy: 1).frame)
        XCTAssertEqual(first.minY, second.minY, accuracy: 1, "They stand below each other")
        XCTAssertGreaterThan(second.minX, first.maxX)
        capture("58-same-time")
        tapWhenStill(open.firstMatch)
        XCTAssertTrue(app.buttons["Mark Work as not done"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(open.count, 1, "Both were ticked off")
        capture("59-same-time-done")
    }

    func testCalendarShowsAWeekAndAList() {
        let app = launchEmpty()
        addTask("Dentist", in: app)
        openTab("Calendar", in: app)
        tapWhenStill(app.buttons["Week"].firstMatch)
        XCTAssertTrue(app.buttons["Dentist"].firstMatch.waitForExistence(timeout: 5))
        capture("19-week")
        turnCalendar(forward: true, in: app)
        XCTAssertTrue(app.buttons["Dentist"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Calendar"].firstMatch.isSelected, "The arrow opened another tab")
        tapWhenStill(app.buttons["backToToday"].firstMatch)
        tapWhenStill(app.buttons["List"].firstMatch)
        XCTAssertTrue(app.buttons["Mark Dentist as done"].firstMatch.waitForExistence(timeout: 5))
        capture("20-list")
        // A tap in the month opens the day there, and the tasks can be hidden.
        tapWhenStill(app.buttons["Month"].firstMatch)
        let today = app.buttons[Date().formatted(date: .complete, time: .omitted)].firstMatch
        // The page is still turning when the button answers.
        Thread.sleep(forTimeInterval: 1)
        capture("68-month")
        // It opens below its week, and the task in it works.
        let day = app.descendants(matching: .any)["openDay"].firstMatch
        XCTAssertFalse(day.exists)
        tapWhenStill(today)
        XCTAssertTrue(day.waitForExistence(timeout: 5), "The day did not open")
        let check = app.buttons["Mark Dentist as done"].firstMatch
        waitUntilStill(check)
        XCTAssertTrue(check.isHittable, "The open day is not in sight")
        capture("69-open-day")
        check.tap()
        XCTAssertTrue(app.buttons["Mark Dentist as not done"].firstMatch.waitForExistence(timeout: 5))
        tapWhenStill(today)
        XCTAssertTrue(day.waitForNonExistence(timeout: 5), "The day did not close")
        // The months go on below each other.
        let title = app.buttons["calendarTitle"].firstMatch, month = title.label
        for _ in 0..<3 { scrollMonth(forward: true, in: app) }
        XCTAssertNotEqual(title.label, month, "The title kept its month")
        capture("69-next-month")
        tapWhenStill(app.buttons["backToToday"].firstMatch)
        waitUntilStill(today)
        XCTAssertTrue(today.isHittable)
        XCTAssertEqual(title.label, month)
        tapWhenStill(app.buttons["Day"].firstMatch)
        let dentist = app.buttons["Dentist"].firstMatch
        XCTAssertTrue(dentist.waitForExistence(timeout: 5))
        tapWhenStill(app.buttons["calendarsButton"].firstMatch)
        let shows = app.switches["Show To Do tasks"].firstMatch
        XCTAssertTrue(shows.waitForExistence(timeout: 5))
        shows.switches.firstMatch.tap()
        tapWhenStill(app.buttons["Done"].firstMatch)
        XCTAssertTrue(dentist.waitForNonExistence(timeout: 5))
    }

    #if os(iOS)
    func testSwipeGoesToTheNextCalendarView() {
        let app = launchEmpty()
        openTab("Calendar", in: app)
        let names = ["List", "Day", "3 Days", "Week", "Month"]
        tapWhenStill(app.buttons["List"].firstMatch)
        // One more at both ends, where there is nothing further.
        for (index, name) in (names.dropFirst() + ["Month"]).enumerated() {
            swipeCalendar(forward: true, in: app)
            XCTAssertTrue(app.buttons[name].firstMatch.wait(for: \.isSelected, toEqual: true, timeout: 5), "Not at \(name)")
            XCTAssertTrue(app.buttons["Calendar"].firstMatch.isSelected, "The swipe opened another tab")
            waitUntilStill(app.buttons[name].firstMatch)
            capture("83-\(index)-swiped-to-\(name)")
        }
        for name in names.dropLast().reversed() + ["List"] {
            swipeCalendar(forward: false, in: app)
            XCTAssertTrue(app.buttons[name].firstMatch.wait(for: \.isSelected, toEqual: true, timeout: 5), "Not at \(name)")
            XCTAssertTrue(app.buttons["Calendar"].firstMatch.isSelected, "The swipe opened another tab")
        }
    }

    private func swipeCalendar(forward: Bool, in app: XCUIApplication) {
        // Not on the edge, where a swipe can belong to the system.
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.6))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.6))
        (forward ? right : left).press(
            forDuration: 0.02, thenDragTo: forward ? left : right, withVelocity: .fast, thenHoldForDuration: 0
        )
        // Until the view stands still, a swipe only stops it.
        Thread.sleep(forTimeInterval: 1)
    }

    func testCalendarAndRemindersAtNight() {
        let app = launchEmpty(arguments: ["-appearance", "dark"])
        for title in ["Dentist", "Groceries", "Water all the plants"] { addTask(title, in: app) }
        openTab("Calendar", in: app)
        for (index, mode) in ["Month", "Week", "3 Days", "Day", "List"].enumerated() {
            tapWhenStill(app.buttons[mode].firstMatch)
            XCTAssertTrue(app.buttons[mode].firstMatch.isSelected)
            // The page before it fades out.
            Thread.sleep(forTimeInterval: 1)
            capture("80-\(index)-calendar-at-night")
        }
        // The round mark in the list does the same as on To Do.
        tapWhenStill(app.buttons["Mark Dentist as done"].firstMatch)
        XCTAssertTrue(app.buttons["Mark Dentist as not done"].firstMatch.waitForExistence(timeout: 5))
        tapWhenStill(app.buttons["calendarsButton"].firstMatch)
        XCTAssertTrue(app.switches["Show To Do tasks"].firstMatch.waitForExistence(timeout: 5))
        capture("81-calendar-settings-at-night")
        tapWhenStill(app.buttons["Done"].firstMatch)
        openTab("Reminders", in: app)
        tapWhenStill(app.buttons["Scheduled (2)"].firstMatch)
        capture("82-reminders-at-night")
    }
    #endif

    func testWelcomeScreensSetUpWhatSomeoneUses() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetData", "-showsWelcome"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Welcome to Displini"].waitForExistence(timeout: 20))
        capture("21-welcome")
        XCTAssertFalse(app.buttons["Back"].exists)
        for page in ["Terms of Use", "Privacy"] {
            tapWhenStill(app.links[page].firstMatch)
            XCTAssertTrue(app.navigationBars[page].waitForExistence(timeout: 5), "\(page) did not open")
            tapWhenStill(app.navigationBars[page].buttons["Done"].firstMatch)
            XCTAssertTrue(app.navigationBars[page].waitForNonExistence(timeout: 5))
        }
        answer("Welcome to Displini", with: "Get started", in: app)
        waitForStep("About you", in: app)
        tapWhenStill(app.buttons["Woman"].firstMatch)
        answer("About you", with: "Continue", in: app)
        answer("When does your day start and end", with: "Continue", in: app)
        waitForStep("Do you want to add work or school", in: app)
        XCTAssertFalse(app.buttons["Continue"].exists, "Going on without an answer is the button that says no")
        app.buttons["Back"].firstMatch.tap()
        waitForStep("When does your day start and end", in: app)
        // One row up from 7:00. It started at the top of its list once, and went to 3:15.
        let wheel = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Start'")).firstMatch
        XCTAssertTrue((wheel.value as? String ?? "").contains("7:00"))
        let middle = wheel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(
            forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -65)), withVelocity: .slow,
            thenHoldForDuration: 0.3
        )
        let turned = NSPredicate(format: "value CONTAINS '7:15' OR value CONTAINS '7:30'")
        expectation(for: turned, evaluatedWith: wheel)
        waitForExpectations(timeout: 5)
        answer("When does your day start and end", with: "Continue", in: app)
        waitForStep("Do you want to add work or school", in: app)
        tapWhenStill(app.buttons["Both"].firstMatch)
        answer("Do you want to add work or school", with: "Continue", in: app)
        waitForStep("When do you work", in: app)
        let pause = app.switches["I have a break"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        turnOn(pause)
        answer("When do you work", with: "Continue", in: app)
        answer("When do you have school", with: "Skip", in: app)
        waitForStep("What else do you want to plan", in: app)
        XCTAssertTrue(app.buttons["Only tasks for now"].exists)
        for name in ["Workout", "Food", "Water", "Medication"] { tapWhenStill(app.buttons[name].firstMatch) }
        answer("What else do you want to plan", with: "Continue", in: app)
        // An answer that is taken back leaves nothing behind.
        waitForStep("When do you work out", in: app)
        XCTAssertFalse(app.buttons["Continue"].firstMatch.isEnabled, "A workout without a day can be added")
        tapWhenStill(app.buttons["Tuesday"].firstMatch)
        answer("When do you work out", with: "Continue", in: app)
        waitForStep("When do you eat", in: app)
        app.buttons["Back"].firstMatch.tap()
        answer("When do you work out", with: "Skip", in: app)
        answer("When do you eat", with: "Continue", in: app)
        waitForStep("How much do you want to drink", in: app)
        tapWhenStill(app.buttons["More"].firstMatch)
        answer("How much do you want to drink", with: "Continue", in: app)
        waitForStep("What medication do you take", in: app)
        XCTAssertFalse(app.buttons["Continue"].firstMatch.isEnabled, "Medication without a name can be added")
        let another = app.buttons["Add Another Medication"].firstMatch
        // After 8:00 there is a row more above it.
        scroll(to: another, in: app)
        XCTAssertFalse(another.isEnabled)
        for name in ["Vitamin D", "Creatine"] {
            if name == "Creatine" { scroll(to: another, in: app); tapWhenStill(another) }
            let field = app.textFields["welcomeName"].firstMatch
            for _ in 0..<3 where !(field.exists && field.isHittable) { app.swipeDown() }
            tapWhenStill(field)
            field.typeText(name + "\n")
        }
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Vitamin D'")).firstMatch.exists)
        answer("What medication do you take", with: "Continue", in: app)
        waitForStep("This is your day", in: app)
        let work = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Work' AND label CONTAINS '–'")).firstMatch
        XCTAssertTrue(work.waitForExistence(timeout: 5), "Work is not in the plan")
        for name in ["Break", "Vitamin D", "Creatine"] {
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name))
                .firstMatch.exists, "\(name) is not in the plan")
        }
        answer("This is your day", with: "Continue", in: app)
        waitForStep("Keep your plan with you", in: app)
        tapWhenStill(app.buttons["Sign in with Google"].firstMatch)
        let note = app.alerts["Signing in doesn't work yet"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        tapWhenStill(note.buttons["OK"])
        answer("Keep your plan with you", with: "Continue without an account", in: app)
        XCTAssertTrue(app.buttons["Water"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Steps"].firstMatch.exists, "A skipped feature is on the day")
        let lunch = app.buttons["Log Lunch"].firstMatch
        scroll(to: lunch, in: app)
        XCTAssertTrue(lunch.exists, "Lunch is not on the day")
        openFeature("work", in: app)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Work' AND label CONTAINS '–'"))
            .firstMatch.waitForExistence(timeout: 5), "The work hours were not added")
        closeFeature(in: app)
        openFeature("sport", in: app)
        XCTAssertTrue(app.buttons["Add Workout"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workout'")).firstMatch.exists)
        closeFeature(in: app)

        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["To Do"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["Welcome to Displini"].exists)
    }

    func testTheWelcomeScreensReopenOnceAndKeepEverything() {
        let app = launchEmpty()
        addTask("Morning run", in: app)
        app.buttons["Mark Morning run as done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark Morning run as not done"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = ["-reopensWelcome"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Welcome to Displini"].waitForExistence(timeout: 20))
        tapWhenStill(app.buttons["Get started"].firstMatch)
        answer("About you", with: "Skip", in: app)
        answer("When does your day start and end", with: "Continue", in: app)
        tapWhenStill(app.buttons["Work"].firstMatch)
        answer("Do you want to add work or school", with: "Continue", in: app)
        answer("When do you work", with: "Continue", in: app)
        answer("What else do you want to plan", with: "Only tasks for now", in: app)
        waitForStep("This is your day", in: app)
        answer("This is your day", with: "Continue", in: app)
        answer("Keep your plan with you", with: "Continue without an account", in: app)
        XCTAssertTrue(app.staticTexts["Welcome to Displini"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Mark Morning run as not done"].waitForExistence(timeout: 5))
        openFeature("work", in: app)
        let hours = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Work' AND label CONTAINS '–'"))
        XCTAssertTrue(hours.firstMatch.waitForExistence(timeout: 5), "Trying the setup out didn't add work")
        closeFeature(in: app)

        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["Mark Morning run as not done"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["Welcome to Displini"].exists, "The welcome screens came back a second time")
    }

    func testTheWelcomeScreensDoNotAddWorkTwice() {
        let app = launchEmpty()
        openFeature("work", in: app)
        app.buttons["Add Work Hours"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["blockName"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Save"].firstMatch.tap()
        let hours = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Work' AND label CONTAINS '–'"))
        XCTAssertTrue(hours.firstMatch.waitForExistence(timeout: 5))
        closeFeature(in: app)

        app.terminate()
        app.launchArguments = ["-reopensWelcome"]
        app.launch()
        tapWhenStill(app.buttons["Get started"].firstMatch)
        answer("About you", with: "Skip", in: app)
        answer("When does your day start and end", with: "Continue", in: app)
        tapWhenStill(app.buttons["Work"].firstMatch)
        answer("Do you want to add work or school", with: "Continue", in: app)
        answer("When do you work", with: "Continue", in: app)
        answer("What else do you want to plan", with: "Only tasks for now", in: app)
        waitForStep("This is your day", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'You already have these'"))
            .firstMatch.exists)
        tapWhenStill(app.buttons["Skip all"].firstMatch)
        openFeature("work", in: app)
        XCTAssertTrue(hours.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(hours.count, 1, "The work hours were added twice")
        closeFeature(in: app)
    }

    func testTheSetupAndTheTourOpenFromSettings() {
        let app = launchEmpty()
        openSettings(in: app)
        let tour = app.buttons["How Displini works"].firstMatch
        scroll(to: tour, in: app)
        tapWhenStill(tour)
        XCTAssertTrue(app.navigationBars["How Displini works"].waitForExistence(timeout: 5))
        capture("55-tour")
        app.navigationBars.buttons["Settings"].firstMatch.tap()
        let setup = app.buttons["Go through the setup again"].firstMatch
        scroll(to: setup, in: app)
        tapWhenStill(setup)
        XCTAssertTrue(app.staticTexts["Welcome to Displini"].waitForExistence(timeout: 5))
        tapWhenStill(app.buttons["Get started"].firstMatch)
        tapWhenStill(app.buttons["Skip all"].firstMatch)
        XCTAssertTrue(app.staticTexts["Welcome to Displini"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Settings"].exists)
    }

    func testPrivacySourcesAndExportOpenFromSettings() {
        let app = launchEmpty()
        openSettings(in: app)
        for (link, title, text) in [
            ("Privacy", "Privacy", "What you enter in Displini is stored"),
            ("Terms of Use", "Terms of Use", "These terms are an agreement"),
            ("Where the numbers come from", "Sources", "Displini gives estimates"),
        ] {
            let button = app.buttons[link].firstMatch
            scroll(to: button, in: app)
            tapWhenStill(button)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            let start = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
            XCTAssertTrue(start.waitForExistence(timeout: 5))
            capture("56-\(title)")
            app.swipeUp()
            capture("57-\(title)")
            app.navigationBars.buttons["Settings"].firstMatch.tap()
            // Until the page is gone, it can still catch the next tap.
            XCTAssertTrue(app.navigationBars[title].waitForNonExistence(timeout: 5))
        }
        let export = app.buttons["Export My Data"].firstMatch
        scroll(to: export, in: app)
        tapWhenStill(export)
        // The system's own screen, where the person picks a place.
        XCTAssertTrue(app.buttons["Save"].firstMatch.waitForExistence(timeout: 20))
        capture("58-export")
    }

    private func waitForStep(_ title: String, in app: XCUIApplication) {
        let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5), "The step '\(title)' did not come")
    }

    private func answer(_ title: String, with button: String, in app: XCUIApplication) {
        waitForStep(title, in: app)
        capture("22-welcome-\(title)")
        tapWhenStill(app.buttons[button].firstMatch)
    }

    /// With made-up data, because a test can't answer Apple's question.
    func testAppleHealthFillsFoodAndSteps() throws {
        #if os(macOS)
        throw XCTSkip("A Mac has no Health data")
        #else
        let app = launchEmpty(arguments: ["-sampleHealth"])
        openFeature("food", in: app)
        let health = app.switches["usesHealth"].firstMatch
        scroll(to: health, in: app)
        turnOn(health)
        let meal = app.staticTexts["Oatmeal"].firstMatch
        // Slowly, because on iPad a quick swipe goes past the meals to the top, where they are out of sight again.
        for _ in 0..<8 where !(meal.exists && meal.isHittable) { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(meal.waitForExistence(timeout: 5), "Food from Health is not in the diary")
        XCTAssertTrue(app.staticTexts["From Sample Diary, through Apple Health"].firstMatch.exists)
        let burned = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS '431 calories burned'")).firstMatch
        for _ in 0..<5 where !burned.exists { app.swipeDown() }
        XCTAssertTrue(burned.exists, "Calories burned don't come from Health")
        capture("food-health")
        closeFeature(in: app)

        openFeature("steps", in: app)
        let workout = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Running'")).firstMatch
        scroll(to: workout, in: app)
        XCTAssertTrue(workout.exists, "The workout is missing")
        capture("steps-health")
        #endif
    }

    func testAPeriodTakesTwoTaps() {
        let app = launchEmpty()
        openFeature("cycle", in: app)
        tapWhenStill(app.buttons["My period started"].firstMatch)
        XCTAssertTrue(app.navigationBars["My period started"].waitForExistence(timeout: 5))
        tapWhenStill(app.buttons["Save"].firstMatch)
        let next = app.descendants(matching: .any)["nextPeriod"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5), "There is no estimate after the first day")
        XCTAssertFalse(app.buttons["My period started"].exists, "A period can start twice on one day")
        // The next days can be expected ones, which end with "Period expected".
        let today = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cycle-' AND label ENDSWITH ', Period'"))
        XCTAssertEqual(today.count, 1, "The month doesn't show the day")
        capture("cycle-started")

        let situation = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'My situation'")).firstMatch
        scroll(to: situation, in: app)
        tapWhenStill(situation)
        tapWhenStill(app.buttons["Pregnant"].firstMatch)
        for _ in 0..<5 where !app.staticTexts["Estimates are paused while you are pregnant."].exists { app.swipeDown() }
        XCTAssertTrue(app.staticTexts["Estimates are paused while you are pregnant."].waitForExistence(timeout: 5))
        XCTAssertFalse(next.exists, "A period is expected during a pregnancy")
    }

    func testPeriodsComeFromHealthAndGoToTheDoctor() throws {
        #if os(macOS)
        throw XCTSkip("A Mac has no Health data")
        #else
        let app = launchEmpty(arguments: ["-sampleHealth"])
        openFeature("cycle", in: app)
        let fill = app.buttons["cycleFromHealth"].firstMatch
        scroll(to: fill, in: app)
        tapWhenStill(fill)
        let added = app.alerts["12 days added"].firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 5))
        added.buttons["OK"].firstMatch.tap()
        XCTAssertTrue(added.waitForNonExistence(timeout: 5))
        capture("cycle-settings")
        let next = app.descendants(matching: .any)["nextPeriod"].firstMatch
        for _ in 0..<6 where !(next.exists && next.isHittable) { app.swipeDown() }
        XCTAssertTrue(next.exists, "The periods from Health give no estimate")
        capture("cycle-month")
        let report = app.buttons["Overview for your doctor"].firstMatch
        scroll(to: report, in: app)
        tapWhenStill(report)
        XCTAssertTrue(app.descendants(matching: .any)["cycleReport"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Share or Print"].firstMatch.exists, "There is no PDF to share")
        capture("cycle-report")
        app.navigationBars.buttons.firstMatch.tap()
        tapWhenStill(app.buttons["Good to know"].firstMatch)
        XCTAssertTrue(app.navigationBars["Good to know"].waitForExistence(timeout: 5))
        capture("cycle-info")
        #endif
    }

    func testStepsCanBeAddedByHand() {
        let app = launchEmpty()
        openFeature("steps", in: app)
        let field = app.textFields["Add steps"].firstMatch
        scroll(to: field, in: app)
        field.tap()
        field.typeText("2500")
        // The sheet on an iPad moves up for the keyboard.
        tapWhenStill(app.buttons["Add"].firstMatch)
        XCTAssertTrue(app.staticTexts["Added today"].firstMatch.waitForExistence(timeout: 5))
        capture("27-steps")
        closeFeature(in: app)
        let card = app.buttons["Steps"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue((card.value as? String ?? "").contains("500"))
    }

    func testSettingsForColorAndNewTasksAreKept() {
        var app = launchEmpty()
        openSettings(in: app)
        app.buttons["accent-purple"].firstMatch.tap()
        XCTAssertTrue(app.buttons["accent-purple"].firstMatch.isSelected)
        capture("24-settings-purple")
        let icon = app.buttons["icon-Sunset"].firstMatch
        scroll(to: icon, in: app)
        XCTAssertTrue(icon.exists)
        capture("25-settings-icons")

        app.terminate()
        app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["featuresButton"].firstMatch.waitForExistence(timeout: 20))
        capture("26-to-do-purple")
        openSettings(in: app)
        XCTAssertTrue(app.buttons["accent-purple"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["accent-purple"].firstMatch.isSelected)
    }

    func testTheLookOfTheCurrentTaskCanBeChosen() {
        let app = launchEmpty(arguments: ["-opensAtNow"])
        // Going on now, unless the day has just begun.
        let now = Calendar.current.dateComponents([.hour, .minute], from: .now)
        let start = max(0, (now.hour ?? 0) * 60 + (now.minute ?? 0) - 40)
        app.buttons["addButton"].firstMatch.tap()
        let field = app.descendants(matching: .any)["taskTitle"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Sketch \(String(format: "%02d:%02d", start / 60, start % 60)) 90 min")
        XCTAssertTrue(app.buttons["typed-length"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Save"].firstMatch.tap()
        let card = app.buttons["Mark Sketch as done"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        capture("look-flow")

        openSettings(in: app)
        let ink = app.buttons["look-ink"].firstMatch
        scroll(to: ink, in: app)
        XCTAssertTrue(app.buttons["look-flow"].firstMatch.isSelected)
        tapWhenStill(ink)
        XCTAssertTrue(ink.isSelected)
        capture("look-settings")

        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        capture("look-ink")
        // As if each of them was chosen.
        for look in ["lines", "dots", "fill", "plain"] {
            app.terminate()
            app.launchArguments = ["-currentTaskLook", look]
            app.launch()
            XCTAssertTrue(card.waitForExistence(timeout: 20))
            capture("look-\(look)")
        }
    }

    private func openSettings(in app: XCUIApplication) {
        app.buttons["featuresButton"].firstMatch.tap()
        let link = app.buttons["Settings"].firstMatch
        scroll(to: link, in: app)
        tapWhenStill(link)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    /// Opens every screen once, and keeps a picture of each.
    func testEveryFeatureOpens() {
        openAndClose(["work", "school", "cycle", "medication", "water"], in: launchEmpty())
    }

    func testTheOtherFeaturesOpen() {
        openAndClose(["food", "sport", "steps", "sleep", "journal"], in: launchEmpty())
    }

    private func openAndClose(_ features: [String], in app: XCUIApplication) {
        for feature in features {
            openFeature(feature, in: app)
            capture("feature-\(feature)")
            closeFeature(in: app)
        }
    }

    func testStatisticsAndSettingsOpen() {
        let app = launchEmpty()
        for screen in ["Statistics", "Settings"] {
            app.buttons["featuresButton"].firstMatch.tap()
            let link = app.buttons[screen].firstMatch
            scroll(to: link, in: app)
            link.tap()
            XCTAssertTrue(app.navigationBars[screen].waitForExistence(timeout: 5))
            capture("feature-\(screen)")
            closeFeature(in: app)
        }
    }

    private func openFeature(_ name: String, in app: XCUIApplication) {
        app.buttons["featuresButton"].firstMatch.tap()
        let link = app.descendants(matching: .any)["feature-\(name)"].firstMatch
        // While the menu slides in, a link below its edge can count as tappable, and then the tap misses.
        waitUntilStill(app.descendants(matching: .any)["feature-work"].firstMatch)
        if name == "work" { capture("9-features") }
        scroll(to: link, in: app)
        tapWhenStill(link)
        XCTAssertTrue(link.waitForNonExistence(timeout: 5), "\(name) did not open")
    }

    /// Goes back to the menu, then closes it.
    private func closeFeature(in app: XCUIApplication) {
        // On iPad, the main screen's own "Features" button is still there behind the menu.
        app.navigationBars.buttons
            .matching(NSPredicate(format: "label == 'Features' AND identifier != 'featuresButton'")).firstMatch.tap()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
    }

    private func launchEmpty(arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetData"] + arguments
        app.launch()
        let wakeUp = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wake up'")).firstMatch
        XCTAssertTrue(wakeUp.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mark '")).firstMatch.exists)
        // The timeline already says how much is free.
        XCTAssertFalse(app.staticTexts["Nothing planned"].exists)
        return app
    }

    private func openTab(_ name: String, in app: XCUIApplication) {
        let tab = app.buttons[name].firstMatch
        // The bar is hidden while typing. Scrolling puts the keyboard away.
        if !tab.waitForExistence(timeout: 2) { app.swipeDown() }
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.tap()
    }

    /// A tab slides in after it was picked. A tap during that slide lands on whatever lies next to the element.
    private func tapWhenStill(_ element: XCUIElement) {
        waitUntilStill(element)
        element.tap()
    }

    private func waitUntilStill(_ element: XCUIElement) {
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
    }

    /// Taps the control itself, because tapping the middle of the row does nothing.
    private func turnOn(_ toggle: XCUIElement) {
        let control = toggle.switches.firstMatch
        (control.exists ? control : toggle).tap()
    }

    private func openEditor(of title: String, in app: XCUIApplication) {
        #if os(iOS)
        app.buttons["Mark \(title) as done"].firstMatch.swipeLeft()
        #endif
        tapWhenStill(app.buttons["Edit \(title)"].firstMatch)
    }

    private func scroll(to element: XCUIElement, in app: XCUIApplication) {
        // A row that is cut off by the bottom edge counts as hittable, but a tap on its middle misses it.
        let edge = app.frame.maxY - 40
        for _ in 0..<7 where !(element.exists && element.isHittable && element.frame.midY < edge) {
            app.swipeUp()
            // Halfway a scroll the place of a row can't be told.
            if element.exists { waitUntilStill(element) }
        }
        // One swipe can go too far. Behind the bar at the top it counts as hittable too, and the bar gets the tap.
        for _ in 0..<3 where element.exists && app.navigationBars.allElementsBoundByIndex.contains(where: {
            $0.frame.intersects(element.frame)
        }) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 100)))
        }
    }

    /// Waits for the words with the day and time to leave the title.
    private func hasTitle(_ title: String, _ field: XCUIElement) -> Bool {
        let isShort = NSPredicate { element, _ in
            ((element as? XCUIElement)?.value as? String)?.trimmingCharacters(in: .whitespaces) == title
        }
        return XCTWaiter().wait(for: [expectation(for: isShort, evaluatedWith: field)], timeout: 10) == .completed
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
