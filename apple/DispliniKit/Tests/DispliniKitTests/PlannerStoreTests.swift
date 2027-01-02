import Foundation
import SwiftData
import Testing
@testable import DispliniKit

struct PlannerStoreTests {
    private let folder = URL.temporaryDirectory.appending(path: "PlannerStoreTests-\(UUID().uuidString)")
    private let day = DayKey("2026-12-27")!
    private let date = Date(timeIntervalSince1970: 1_000_000)

    @Test func workIsDoneOnceEachPartIs() {
        let day = DayKey("2026-12-29")!, other = DayKey("2026-12-30")!
        let work = WeeklyBlock(kind: .work, firstDay: day)
        work.start = 480; work.end = 930; work.breaks = [TimeSpan(start: 720, end: 750)]
        let parts = work.parts
        #expect(parts.count == 2)
        work.setPartDone(true, parts[0], on: day)
        #expect(work.isPartDone(parts[0], on: day) && !work.isPartDone(parts[1], on: day) && !work.isDone(on: day))
        #expect(!work.isPartDone(parts[0], on: other))
        work.setPartDone(true, parts[1], on: day)
        #expect(work.isDone(on: day))
        #expect(work.checkedItems.isEmpty)
        // Taking one back leaves the other.
        work.setPartDone(false, parts[0], on: day)
        #expect(!work.isDone(on: day) && !work.isPartDone(parts[0], on: day) && work.isPartDone(parts[1], on: day))
        work.setDone(true, on: day)
        #expect(work.isPartDone(parts[0], on: day) && work.isPartDone(parts[1], on: day))
    }

    /// iCloud refuses a database that breaks one of these rules.
    @Test func everyModelFitsICloud() {
        let schema = Schema(DispliniSchema.models)
        #expect(schema.entities.count == DispliniSchema.models.count)
        for entity in schema.entities {
            #expect(entity.uniquenessConstraints.isEmpty, "\(entity.name) has something unique")
            for attribute in entity.attributes {
                #expect(!attribute.isUnique, "\(entity.name).\(attribute.name) is unique")
                #expect(
                    attribute.isOptional || attribute.defaultValue != nil,
                    "\(entity.name).\(attribute.name) needs a default value"
                )
            }
            for relationship in entity.relationships {
                #expect(relationship.isOptional, "\(entity.name).\(relationship.name) must be optional")
            }
        }
    }

    @Test func healthAndMailNeverSync() {
        let synced = Set(DispliniSchema.synced.map { "\($0)" })
        let local = [
            "Medication", "CycleDay", "Meal", "SavedFood", "SavedMeal", "WaterDrink", "StepDay", "MailAccount",
            "EventSuggestion",
        ]
        for type in local {
            #expect(!synced.contains(type), "\(type) must stay on the device")
        }
    }

    @Test func copiesTakeEveryProperty() throws {
        let samples = samples()
        #expect(Set(samples.map { "\(type(of: $0.filled))" }) == Set(DispliniSchema.models.map { "\($0)" }))
        for sample in samples { try check(sample.filled, against: sample.blank) }
    }

    private func check<Model: StoredModel>(_ filled: Model, against blank: any StoredModel) throws {
        let copy = filled.copyForMove()
        let blank = try #require(blank as? Model)
        let properties = Model.schemaMetadata.compactMap { property -> (String, AnyKeyPath)? in
            let parts = Mirror(reflecting: property).children
            guard let name = parts.first(where: { $0.label == "name" })?.value as? String,
                  let path = parts.first(where: { $0.label == "keypath" })?.value as? AnyKeyPath else { return nil }
            return (name, path)
        }
        try #require(!properties.isEmpty && properties.count == Model.schemaMetadata.count)
        for (name, path) in properties {
            let value = String(describing: filled[keyPath: path])
            #expect(value != String(describing: blank[keyPath: path]), "Give \(Model.self).\(name) a value in samples()")
            #expect(value == String(describing: copy[keyPath: path]), "copyForMove() forgets \(Model.self).\(name)")
        }
    }

    @Test func withoutSyncEverythingStaysInOneFile() throws {
        let store = PlannerStore(folder: folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        try fill(store.open())
        #expect(try count(PlannerTask.self, in: store.open()) == 1)
        #expect(!store.isSplit)
        #expect(!exists("Synced.store"))
    }

    @Test func turningSyncOnKeepsEverythingAndTheOriginal() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let before = PlannerStore(folder: folder), after = PlannerStore(folder: folder, splits: true)
        try fill(before.open())

        // The second time nothing may be copied again.
        for _ in 0..<2 {
            let container = try after.open()
            for type in DispliniSchema.synced + DispliniSchema.local {
                #expect(try count(type, in: container) == 1, "\(type)")
            }
            let task = try #require(try ModelContext(container).fetch(FetchDescriptor<PlannerTask>()).first)
            #expect(task.title == "Dinner" && task.checklist.map(\.text) == ["Rice"])
            let block = try #require(try ModelContext(container).fetch(FetchDescriptor<WeeklyBlock>()).first)
            #expect(block.breaks == [TimeSpan(start: 1, end: 2)])
        }
        #expect(after.isSplit)
        #expect(try count(Medication.self, in: before.openOriginal()) == 1)
    }

    @Test func healthIsNotInTheFileThatSyncs() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try fill(PlannerStore(folder: folder).open())
        _ = try PlannerStore(folder: folder, splits: true).open()
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        func holds(_ text: String, in name: String) throws -> Bool {
            try files.filter { $0.lastPathComponent.hasPrefix(name) }
                .contains { try Data(contentsOf: $0).range(of: Data(text.utf8)) != nil }
        }
        #expect(try holds("Dinner", in: "Synced.store"))
        #expect(try !holds("Ibuprofen", in: "Synced.store"))
        #expect(try holds("Ibuprofen", in: "Local.store"))
    }

    @Test func changesAfterTheMoveAreKept() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try fill(PlannerStore(folder: folder).open())
        let context = ModelContext(try PlannerStore(folder: folder, splits: true).open())
        for task in try context.fetch(FetchDescriptor<PlannerTask>()) { context.delete(task) }
        context.insert(PlannerTask(title: "New"))
        context.insert(WaterDrink(ml: 250, day: day))
        try context.save()

        // Also by a build without iCloud: the original is out of date by now.
        let titles = try ModelContext(PlannerStore(folder: folder).open()).fetch(FetchDescriptor<PlannerTask>()).map(\.title)
        #expect(titles == ["New"])
    }

    @Test func deletingEverythingAlsoDeletesTheOriginal() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try fill(PlannerStore(folder: folder).open())
        // Still in use, so it stays.
        try PlannerStore(folder: folder).removeOriginal()
        #expect(exists("default.store"))
        let store = PlannerStore(folder: folder, splits: true)
        _ = try store.open()
        try store.removeOriginal()
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
        #expect(!left.contains { $0.contains("default") }, "\(left)")
    }

    @Test func aNewInstallStartsEmpty() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try PlannerStore(folder: folder, splits: true).open()
        #expect(try count(PlannerTask.self, in: container) == 0)
        #expect(!exists("default.store"))
    }

    // MARK: Samples

    private func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: name).path(percentEncoded: false))
    }

    private func count<Model: PersistentModel>(_ type: Model.Type, in container: ModelContainer) throws -> Int {
        try ModelContext(container).fetchCount(FetchDescriptor<Model>())
    }

    private func fill(_ container: ModelContainer) throws {
        let context = ModelContext(container)
        for sample in samples() { context.insert(sample.filled) }
        try context.save()
    }

    /// One of each model with no value left at its default, next to an empty one.
    private func samples() -> [(filled: any StoredModel, blank: any StoredModel)] {
        let item = ChecklistItem(text: "Rice")

        let task = PlannerTask(title: "Dinner", day: day)
        task.emoji = "🍚"; task.colorHex = "111111"; task.notes = "Notes"; task.isImportant = true
        task.startMinute = 1080; task.durationMinutes = 45; task.alertMinutesBefore = 10; task.calendarID = UUID()
        task.extraAlerts = [60]; task.repeatWeekdays = [2]; task.repeatInterval = 10; task.afterDoneUnitRaw = "week"
        task.createdAt = date; task.completedAt = date; task.repeatRaw = "daily"; task.repeatEndString = "2027-01-01"
        task.completedDays = ["2026-12-27"]; task.skippedDays = ["2026-12-28"]
        task.checklist = [item]; task.checkedItems = [item.id.uuidString]
        task.placeName = "Home"; task.placeAddress = "Street 1"; task.placeLatitude = 51; task.placeLongitude = 5

        let photo = TaskPhoto(taskID: task.id, position: 1, data: Data([1]))
        photo.createdAt = date

        let saved = SavedTask(title: "Run")
        saved.emoji = "🏃"; saved.colorHex = "111111"; saved.notes = "Notes"; saved.isImportant = true
        saved.durationMinutes = 45; saved.alertMinutesBefore = 10; saved.checklist = [item]; saved.createdAt = date
        saved.placeName = "Park"; saved.placeAddress = "Street 2"; saved.placeLatitude = 52; saved.placeLongitude = 6

        let calendar = TaskCalendar(name: "Family", colorHex: "111111")
        calendar.isHidden = true; calendar.createdAt = date

        let block = WeeklyBlock(kind: .school, firstDay: day)
        block.name = "Math"; block.emoji = "📐"; block.colorHex = "111111"; block.detail = "Fall"
        block.start = 600; block.end = 700; block.weekdays = [1]; block.breaks = [TimeSpan(start: 1, end: 2)]
        block.checklist = [item]; block.isActive = false; block.alertMinutesBefore = 5
        block.remindsToStand = true; block.remindsToRestEyes = true; block.remindsToCheckPosture = true; block.createdAt = date
        block.daysOff = ["2026-12-28"]
        block.doneDays = ["2026-12-27"]; block.checkedItems = ["x"]

        let sleep = SleepSchedule()
        sleep.name = "Weekend"; sleep.wake = 500; sleep.bedtime = 30; sleep.weekdays = [5]; sleep.isActive = false
        sleep.hasAlerts = true; sleep.startUp = 10; sleep.windDown = 20
        sleep.startUpColorHex = "111111"; sleep.windDownColorHex = "222222"
        sleep.startUpSteps = [item]; sleep.windDownSteps = [item];
        sleep.startUpActivities = [RoutineActivity(colorHex: "111111")]
        sleep.windDownActivities = [RoutineActivity(colorHex: "222222")]; sleep.createdAt = date
        sleep.doneRoutines = ["startUp@2026-12-27"]; sleep.checkedItems = ["x"]

        let entry = JournalEntry(day: day, minute: 600)
        entry.title = "Title"; entry.text = "Text"; entry.moodRaw = "good"; entry.tags = ["home"]
        entry.place = TaskPlace(name: "Park", address: "Street 1", latitude: 51.4, longitude: 5.5)

        let habit = Habit(name: "Read", start: day)
        habit.emoji = "📖"; habit.colorHex = "111111"; habit.notes = "Notes"; habit.goal = 20; habit.unit = "pages"
        habit.step = 5; habit.plans = [HabitPlan(kind: .perWeek)]; habit.pauses = ["2026-12-28/"]
        habit.entries = ["2026-12-27@5/20"]; habit.alertMinute = 600; habit.showsStreak = false; habit.createdAt = date

        let medication = Medication(firstDay: day)
        medication.name = "Ibuprofen"; medication.dosage = "200 mg"; medication.emoji = "🩹"; medication.colorHex = "111111"
        medication.times = [480]; medication.isAsNeeded = true; medication.isActive = false; medication.hasAlerts = false
        medication.createdAt = date; medication.taken = ["2026-12-27@480"]

        let cycle = CycleDay(day: day)
        cycle.flowRaw = "light"; cycle.isOvulation = true; cycle.symptoms = ["x"]; cycle.symptomLevels = ["x@2"]; cycle.moodRaw = "good"; cycle.notes = "Notes"

        let soup = FoodItem(
            name: "Soup", per100: Nutrition(calories: 50, protein: 4, carbs: 6, fat: 2), portionGrams: 250, isDrink: true
        )
        let meal = Meal(soup, kind: .lunch, day: day)
        meal.createdAt = date
        meal.healthID = "app|1|Soup"; meal.healthSource = "App"

        let food = SavedFood(soup, barcode: "123")
        food.createdAt = date

        let usual = SavedMeal(name: "My lunch", kind: .lunch, parts: [SavedMealPart(meal)])
        usual.createdAt = date

        let water = WaterDrink(ml: 250, day: day)
        water.createdAt = date

        let steps = StepDay(day: day)
        steps.counted = 100; steps.added = 50

        let account = MailAccount(address: "sample@example.com", host: "example.com")
        account.lastMessageID = 7; account.inboxValidity = 8; account.lastChecked = date
        account.usedModel = true; account.createdAt = date

        let event = MailEvent(title: "Dentist", emoji: "🦷", day: day, startMinute: 600)
        let suggestion = EventSuggestion(event, accountID: UUID(), sender: "a", subject: "b")
        suggestion.durationMinutes = 15; suggestion.location = "Here"; suggestion.invitationID = "1"
        suggestion.callLink = "https://example.com"; suggestion.repeatRaw = "daily"; suggestion.repeatEndString = "2027-01-01"
        suggestion.stateRaw = "added"; suggestion.createdAt = date

        let other = DayKey("2025-01-01")!
        let blankEvent = MailEvent(title: "", emoji: "", day: other, startMinute: nil)
        return [
            (task, PlannerTask(title: "")), (photo, TaskPhoto(taskID: UUID(), position: 0, data: Data())), (saved, SavedTask(title: "")), (calendar, TaskCalendar(colorHex: "")),
            (block, WeeklyBlock(kind: .work, firstDay: other)), (sleep, SleepSchedule()),
            (entry, JournalEntry(day: other, minute: 0)), (medication, Medication(firstDay: other)),
            (habit, Habit(name: "", start: other)), (cycle, CycleDay(day: other)), (meal, Meal(name: "", kind: .snack, day: other)), (food, SavedFood(name: "")),
            (usual, SavedMeal(name: "", kind: .snack, parts: [])),
            (water, WaterDrink(ml: 0, day: other)), (steps, StepDay(day: other)),
            (account, MailAccount(address: "", host: "")),
            (suggestion, EventSuggestion(blankEvent, accountID: UUID(), sender: "", subject: "")),
        ]
    }
}
