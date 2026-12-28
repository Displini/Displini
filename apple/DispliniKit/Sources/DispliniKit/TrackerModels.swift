import Foundation
import SwiftData

// Every property has a default and nothing is marked unique, because iCloud
// sync requires both. Days are stored as `DayKey.string`, times as minutes
// after midnight.

/// Something with a checklist that starts fresh each day.
public protocol DailyChecklist: AnyObject {
    /// An item's id and a day, joined by "@".
    var checkedItems: [String] { get set }
}

extension DailyChecklist {
    public func isChecked(_ item: ChecklistItem, on day: DayKey) -> Bool {
        checkedItems.contains("\(item.id.uuidString)@\(day.string)")
    }

    public func setChecked(_ checked: Bool, _ item: ChecklistItem, on day: DayKey) {
        checkedItems.set("\(item.id.uuidString)@\(day.string)", checked)
    }
}

extension Array where Element: Equatable {
    /// Adds or removes a value, so that it is in the array at most once.
    public mutating func set(_ value: Element, _ isPresent: Bool) {
        removeAll { $0 == value }
        if isPresent { append(value) }
    }
}

@Model
public final class Medication {
    public var id: UUID = UUID()
    public var name: String = ""
    public var dosage: String = ""
    public var emoji: String = "💊"
    public var colorHex: String = "00CC7A"
    /// Empty for an all-day medication and one that is taken when needed.
    public var times: [Int] = []
    public var isAsNeeded: Bool = false
    public var isActive: Bool = true
    public var hasAlerts: Bool = true
    public var firstDay: String = ""
    public var createdAt: Date = Date()
    /// See `doseKey`.
    public var taken: [String] = []

    public init(firstDay: DayKey) {
        self.firstDay = firstDay.string
    }

    /// The doses planned on a day, where nil is one at any time.
    public func doses(on day: DayKey) -> [Int?] {
        guard isActive, !isAsNeeded, day.string >= firstDay else { return [] }
        return times.isEmpty ? [nil] : times.sorted()
    }

    public static func doseKey(_ minute: Int?, on day: DayKey) -> String {
        "\(day.string)@\(minute.map(String.init) ?? "day")"
    }

    public func isTaken(_ minute: Int?, on day: DayKey) -> Bool {
        taken.contains(Self.doseKey(minute, on: day))
    }

    public func setTaken(_ isTaken: Bool, _ minute: Int?, on day: DayKey) {
        taken.set(Self.doseKey(minute, on: day), isTaken)
    }

    public func takenCount(on day: DayKey) -> Int {
        taken.filter { $0.hasPrefix(day.string) }.count
    }
}

/// Something at the same time on fixed days of the week: work, school or a workout.
@Model
public final class WeeklyBlock: DailyChecklist {
    public enum Kind: String, Sendable {
        case work, school, workout
    }

    public var id: UUID = UUID()
    public private(set) var kindRaw: String = "work"
    public var name: String = ""
    public var emoji: String = "💼"
    public var colorHex: String = "00FF99"
    /// The semester of a school schedule, or a note.
    public var detail: String = ""
    public var start: Int = 540
    /// Before `start` when it ends after midnight.
    public var end: Int = 1020
    /// See `DayKey.weekdayIndex`.
    public var weekdays: [Int] = []
    public var breaks: [TimeSpan] = []
    public var checklist: [ChecklistItem] = []
    public var isActive: Bool = true
    /// Minutes before the start, or nil for no alert.
    public var alertMinutesBefore: Int?
    public var remindsToStand: Bool = false
    public var remindsToRestEyes: Bool = false
    public var remindsToCheckPosture: Bool = false
    public var firstDay: String = ""
    public var createdAt: Date = Date()
    public var doneDays: [String] = []
    public var checkedItems: [String] = []

    public init(kind: Kind, firstDay: DayKey) {
        kindRaw = kind.rawValue
        self.firstDay = firstDay.string
    }

    public var kind: Kind { Kind(rawValue: kindRaw) ?? .work }

    public var duration: Int {
        end > start ? end - start : end - start + Timeline.minutesPerDay
    }

    public var schedule: Schedule? {
        guard isActive, let first = DayKey(firstDay) else { return nil }
        return Schedule(start: first, rule: .daily, weekdays: Set(weekdays))
    }

    public func occurs(on day: DayKey) -> Bool {
        schedule?.occurs(on: day) ?? false
    }

    /// Kept with the checklist, under the time it starts at.
    public func isBreakDone(_ pause: TimeSpan, on day: DayKey) -> Bool {
        checkedItems.contains("break-\(pause.start)@\(day.string)")
    }

    public func setBreakDone(_ done: Bool, _ pause: TimeSpan, on day: DayKey) {
        checkedItems.set("break-\(pause.start)@\(day.string)", done)
    }
}

/// A part of a routine with a length of its own, after the routine's main part.
public struct RoutineActivity: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var name = ""
    public var emoji = "✨"
    public var minutes = 10
    public var colorHex: String
    public var note = ""
    public var isActive = true
    public var steps: [ChecklistItem] = []

    public init(colorHex: String) { self.colorHex = colorHex }
}

@Model
public final class SleepSchedule: DailyChecklist {
    public enum Routine: String, CaseIterable, Sendable {
        case startUp, windDown
    }

    public var id: UUID = UUID()
    public var name: String = ""
    public var wake: Int = 420
    /// A time on the clock, so it can be after midnight.
    public var bedtime: Int = 1380
    /// See `DayKey.weekdayIndex`.
    public var weekdays: [Int] = [0, 1, 2, 3, 4, 5, 6]
    public var isActive: Bool = true
    public var hasAlerts: Bool = false
    /// In minutes, or 0 for no routine.
    public var startUp: Int = 0
    public var windDown: Int = 0
    public var startUpColorHex: String = "FFD400"
    public var windDownColorHex: String = "4B1DDB"
    public var startUpSteps: [ChecklistItem] = []
    public var windDownSteps: [ChecklistItem] = []
    public var startUpActivities: [RoutineActivity] = []
    public var windDownActivities: [RoutineActivity] = []
    public var createdAt: Date = Date()
    /// A routine or the id of an activity, and a day, joined by "@".
    public var doneRoutines: [String] = []
    public var checkedItems: [String] = []

    public init() {}

    /// The whole wind down, with its activities, ends at bedtime.
    public var plan: SleepPlan {
        let activities = windDownActivities.filter(\.isActive).map(\.minutes).reduce(0, +)
        return SleepPlan(wake: wake, bedtime: bedtime, windDown: windDown + activities)
    }

    public func isDone(_ activity: RoutineActivity, on day: DayKey) -> Bool {
        doneRoutines.contains("\(activity.id.uuidString)@\(day.string)")
    }

    public func setDone(_ done: Bool, _ activity: RoutineActivity, on day: DayKey) {
        doneRoutines.set("\(activity.id.uuidString)@\(day.string)", done)
    }

    public func isDone(_ routine: Routine, on day: DayKey) -> Bool {
        doneRoutines.contains("\(routine.rawValue)@\(day.string)")
    }

    public func setDone(_ done: Bool, _ routine: Routine, on day: DayKey) {
        doneRoutines.set("\(routine.rawValue)@\(day.string)", done)
    }
}

@Model
public final class JournalEntry {
    public var id: UUID = UUID()
    public var title: String = ""
    public var text: String = ""
    public var dayString: String = ""
    public var minute: Int = 0
    public var moodRaw: String?
    public var tags: [String] = []

    public init(day: DayKey, minute: Int) {
        dayString = day.string
        self.minute = minute
    }
}

/// What was logged about the cycle on one day.
@Model
public final class CycleDay {
    public enum Flow: String, CaseIterable, Sendable {
        case light, medium, heavy
    }

    public var id: UUID = UUID()
    public var dayString: String = ""
    /// Nil when it was not a day of the period.
    public var flowRaw: String?
    public var isOvulation: Bool = false
    public var symptoms: [String] = []
    public var moodRaw: String?
    public var notes: String = ""

    public init(day: DayKey) {
        dayString = day.string
    }

    public var isEmpty: Bool {
        flowRaw == nil && !isOvulation && symptoms.isEmpty && moodRaw == nil && notes.isEmpty
    }
}

@Model
public final class Meal {
    public enum Kind: String, CaseIterable, Sendable {
        case breakfast, lunch, dinner, snack
    }

    public var id: UUID = UUID()
    public var name: String = ""
    public var kindRaw: String = "snack"
    public var dayString: String = ""
    public var createdAt: Date = Date()
    public var calories: Int = 0
    /// Protein, carbs and fat are in grams.
    public var protein: Int = 0
    public var carbs: Int = 0
    public var fat: Int = 0

    public init(name: String, kind: Kind, day: DayKey) {
        self.name = name
        kindRaw = kind.rawValue
        dayString = day.string
    }

    public var kind: Kind { Kind(rawValue: kindRaw) ?? .snack }
}

@Model
public final class WaterDrink {
    public var id: UUID = UUID()
    public var dayString: String = ""
    public var ml: Int = 0
    public var createdAt: Date = Date()

    public init(ml: Int, day: DayKey) {
        self.ml = ml
        dayString = day.string
    }
}

/// The steps of one day.
@Model
public final class StepDay {
    public var id: UUID = UUID()
    public var dayString: String = ""
    /// From the iPhone.
    public var counted: Int = 0
    /// Typed in by the person.
    public var added: Int = 0

    public init(day: DayKey) { dayString = day.string }

    public var total: Int { counted + added }
}

/// A task to use again, without a day or time.
@Model
public final class SavedTask {
    public var id: UUID = UUID()
    public var title: String = ""
    public var emoji: String = "📝"
    public var colorHex: String = "30C4FF"
    public var notes: String = ""
    public var isImportant: Bool = false
    public var durationMinutes: Int = 30
    /// Minutes before the start, or nil for no alert.
    public var alertMinutesBefore: Int?
    public var checklist: [ChecklistItem] = []
    public var createdAt: Date = Date()

    public init(title: String) { self.title = title }
}

public enum DispliniSchema {
    public static var models: [any PersistentModel.Type] {
        [
            PlannerTask.self, Medication.self, WeeklyBlock.self, SleepSchedule.self,
            JournalEntry.self, CycleDay.self, Meal.self, WaterDrink.self, StepDay.self,
            SavedTask.self,
            TaskCalendar.self,
            MailAccount.self, EventSuggestion.self,
        ]
    }
}
