import Foundation
import SwiftData
import Testing
@testable import DispliniKit

struct DataExportTests {
    private let day = DayKey("2026-12-28")!

    /// One of each. A new model has to be here and be `Exportable`.
    private var samples: [any PersistentModel & Exportable] {
        [
            PlannerTask(title: "Dentist", day: day), TaskCalendar(name: "Home", colorHex: "30C4FF"),
            Medication(firstDay: day), WeeklyBlock(kind: .work, firstDay: day), SleepSchedule(),
            JournalEntry(day: day, minute: 600), CycleDay(day: day), Meal(name: "Soup", kind: .lunch, day: day),
            SavedFood(name: "Bread"), SavedMeal(name: "My breakfast", kind: .breakfast, parts: []),
            WaterDrink(ml: 250, day: day), StepDay(day: day), SavedTask(title: "Shopping"),
            TaskPhoto(taskID: UUID(), position: 0, data: Data([1])), MailAccount(address: "a@example.com", host: "example.com"),
            Habit(name: "Read", start: day),
            EventSuggestion(
                MailEvent(title: "Dentist", emoji: "🦷", day: day, startMinute: 600), accountID: UUID(), sender: "a", subject: "b"
            ),
        ]
    }

    @Test func nothingIsLeftOut() throws {
        let samples = samples
        #expect(Set(samples.map { "\(type(of: $0))" }) == Set(DispliniSchema.models.map { "\($0)" }))
        let entities = Schema(DispliniSchema.models).entities
        for sample in samples {
            let entity = try #require(entities.first { $0.name == "\(type(of: sample))" })
            #expect(Set(sample.exported.keys) == Set(entity.attributes.map(\.name)), "\(entity.name)")
        }
    }

    @Test func theFileHoldsWhatWasEntered() throws {
        let container = try ModelContainer(
            for: Schema(DispliniSchema.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        for sample in samples { context.insert(sample) }
        let task = PlannerTask(title: "Call \"Mum\"", day: day)
        task.checklist = [ChecklistItem(text: "Ask about dinner")]
        task.completedAt = Date(timeIntervalSince1970: 0)
        context.insert(task)
        try context.save()

        let settings: [String: Any] = [
            "waterGoalMl": 1800, "links": Data(#"{"a":1}"#.utf8), "hidden": ["x"], "raw": Data([255]),
        ]
        let file = try DataExport.file(from: context, settings: settings, date: Date(timeIntervalSince1970: 0))
        let json = try #require(try JSONSerialization.jsonObject(with: file) as? [String: Any])
        #expect(json["exportedAt"] as? String == "1970-01-01T00:00:00Z")
        let items = try #require(json["items"] as? [String: [[String: Any]]])
        #expect(items.count == DispliniSchema.models.count)
        #expect(items["PlannerTask"]?.count == 2)
        let row = try #require(items["PlannerTask"]?.first { $0["title"] as? String == "Call \"Mum\"" })
        #expect((row["checklist"] as? [[String: Any]])?.first?["text"] as? String == "Ask about dinner")
        #expect(row["completedAt"] as? String == "1970-01-01T00:00:00Z")
        #expect(row["startMinute"] is NSNull)
        let saved = try #require(json["settings"] as? [String: Any])
        #expect(saved["waterGoalMl"] as? Int == 1800)
        #expect((saved["links"] as? [String: Int]) == ["a": 1])
        #expect(saved["raw"] as? String == "/w==")
    }
}
