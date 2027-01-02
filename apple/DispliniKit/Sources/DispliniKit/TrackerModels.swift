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
    public internal(set) var kindRaw: String = "work"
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
    /// Days it doesn't happen, as `DayKey.string`.
    public var daysOff: [String] = []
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
        return Schedule(start: first, rule: .daily, skipped: Set(daysOff), weekdays: Set(weekdays))
    }

    public func occurs(on day: DayKey) -> Bool {
        schedule?.occurs(on: day) ?? false
    }

    public func setDayOff(_ isOff: Bool, on day: DayKey) { daysOff.set(day.string, isOff) }

    /// Kept with the checklist, under the time it starts at.
    public func isBreakDone(_ pause: TimeSpan, on day: DayKey) -> Bool {
        checkedItems.contains("break-\(pause.start)@\(day.string)")
    }

    public func setBreakDone(_ done: Bool, _ pause: TimeSpan, on day: DayKey) {
        checkedItems.set("break-\(pause.start)@\(day.string)", done)
    }

    /// The hours between the breaks.
    public var parts: [TimeSpan] { Timeline.parts(from: start, to: start + duration, breaks: breaks) }

    public func isDone(on day: DayKey) -> Bool { doneDays.contains(day.string) }

    /// All of it, whatever was done in parts.
    public func setDone(_ done: Bool, on day: DayKey) {
        doneDays.set(day.string, done)
        for part in parts { checkedItems.set(key(part, on: day), false) }
    }

    /// It can be done before a break and not yet after it.
    public func isPartDone(_ part: TimeSpan, on day: DayKey) -> Bool {
        isDone(on: day) || checkedItems.contains(key(part, on: day))
    }

    /// The whole is done once each of its parts is.
    public func setPartDone(_ done: Bool, _ part: TimeSpan, on day: DayKey) {
        var finished = parts.filter { isPartDone($0, on: day) }
        finished.set(part, done)
        setDone(finished.count == parts.count, on: day)
        guard !isDone(on: day) else { return }
        for part in finished { checkedItems.set(key(part, on: day), true) }
    }

    private func key(_ part: TimeSpan, on day: DayKey) -> String { "part-\(part.start)@\(day.string)" }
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
    public var placeName: String = ""
    public var placeAddress: String = ""
    public var placeLatitude: Double?
    public var placeLongitude: Double?

    /// How many photos one entry can have. They are `TaskPhoto`s with the id of the entry.
    public static let photoLimit = 5

    public init(day: DayKey, minute: Int) {
        dayString = day.string
        self.minute = minute
    }
}

/// What was logged about the cycle on one day.
@Model
public final class CycleDay {
    public typealias Flow = CycleFlow

    public var id: UUID = UUID()
    public var dayString: String = ""
    /// Nil without any blood.
    public var flowRaw: String?
    public var isOvulation: Bool = false
    public var symptoms: [String] = []
    /// How bad a symptom was, such as "cramps@3". A symptom from before this was asked has none. See `level(of:)`.
    public var symptomLevels: [String] = []
    public var moodRaw: String?
    public var notes: String = ""

    public init(day: DayKey) {
        dayString = day.string
    }

    public var flow: Flow? { flowRaw.flatMap(Flow.init) }

    /// Spotting doesn't make it a day of the period.
    public var isPeriod: Bool { flowRaw != nil && flow != .spotting }

    /// Nil when the symptom wasn't there, or nobody said how bad it was.
    public func level(of symptom: String) -> SymptomLevel? {
        let start = symptom + "@"
        guard symptoms.contains(symptom), let stored = symptomLevels.first(where: { $0.hasPrefix(start) }) else { return nil }
        return Int(stored.dropFirst(start.count)).flatMap(SymptomLevel.init)
    }

    /// Nil takes the symptom away.
    public func setLevel(_ level: SymptomLevel?, of symptom: String) {
        symptoms.removeAll { $0 == symptom }
        symptomLevels.removeAll { $0.hasPrefix(symptom + "@") }
        guard let level else { return }
        symptoms.append(symptom)
        symptomLevels.append("\(symptom)@\(level.rawValue)")
    }

    public var log: CycleLog? {
        DayKey(dayString).map { day in
            CycleLog(
                day: day, flow: flowRaw.map { Flow(rawValue: $0) ?? .medium },
                symptoms: Dictionary(symptoms.map { ($0, level(of: $0)) }, uniquingKeysWith: { first, _ in first })
            )
        }
    }

    public var isEmpty: Bool {
        flowRaw == nil && !isOvulation && symptoms.isEmpty && moodRaw == nil && notes.isEmpty
    }
}

@Model
public final class Meal {
    public enum Kind: String, CaseIterable, Identifiable, Sendable {
        case breakfast, lunch, dinner, snack

        public var id: Self { self }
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
    /// How much was eaten, or 0 when the calories were typed in. What is in it then follows from `per100`.
    public private(set) var grams: Int = 0
    public var portionGrams: Int = 0
    public private(set) var caloriesPer100: Double = 0
    public private(set) var proteinPer100: Double = 0
    public private(set) var carbsPer100: Double = 0
    public private(set) var fatPer100: Double = 0
    /// "food", "drink", or empty when nobody said which.
    public private(set) var formRaw: String = ""
    /// Says which meal in Apple Health this is, or empty for one that the person logged here.
    public internal(set) var healthID: String = ""
    /// The name of the app that wrote it there.
    public internal(set) var healthSource: String = ""

    public init(name: String, kind: Kind, day: DayKey) {
        self.name = name
        kindRaw = kind.rawValue
        dayString = day.string
    }

    /// One portion of a food.
    public convenience init(_ food: FoodItem, kind: Kind, day: DayKey) {
        self.init(name: food.name, kind: kind, day: day)
        portionGrams = food.portionGrams
        caloriesPer100 = food.per100.calories
        proteinPer100 = food.per100.protein
        carbsPer100 = food.per100.carbs
        fatPer100 = food.per100.fat
        isDrink = food.isDrink
        setGrams(food.portionGrams)
    }

    /// Meals from before this was kept go by their name.
    public var isDrink: Bool {
        get { formRaw.isEmpty ? FoodLibrary.drinkNames.contains(name.lowercased()) : formRaw == "drink" }
        set { formRaw = newValue ? "drink" : "food" }
    }

    public var kind: Kind { Kind(rawValue: kindRaw) ?? .snack }

    /// Changes the amount, and with it what is in the meal.
    public func setGrams(_ grams: Int) {
        self.grams = max(0, grams)
        let total = Nutrition(calories: caloriesPer100, protein: proteinPer100, carbs: carbsPer100, fat: fatPer100)
            .amount(grams: self.grams)
        calories = Int(total.calories.rounded())
        protein = Int(total.protein.rounded())
        carbs = Int(total.carbs.rounded())
        fat = Int(total.fat.rounded())
    }

    /// Another app keeps this one, so it can only be changed there.
    public var isFromHealth: Bool { !healthID.isEmpty }

    /// The same again at another time, as something that was logged here.
    public func copy(kind: Kind, day: DayKey) -> Meal {
        let copy = Meal(name: name, kind: kind, day: day)
        (copy.calories, copy.protein, copy.carbs, copy.fat) = (calories, protein, carbs, fat)
        (copy.grams, copy.portionGrams) = (grams, portionGrams)
        (copy.caloriesPer100, copy.proteinPer100) = (caloriesPer100, proteinPer100)
        (copy.carbsPer100, copy.fatPer100) = (carbsPer100, fatPer100)
        copy.formRaw = formRaw
        return copy
    }
}

/// A food that the person added, or found with a barcode.
@Model
public final class SavedFood {
    public var id: UUID = UUID()
    public var name: String = ""
    public var barcode: String = ""
    /// All for 100 grams.
    public var calories: Double = 0
    public var protein: Double = 0
    public var carbs: Double = 0
    public var fat: Double = 0
    public var portionGrams: Int = 100
    public var isDrink: Bool = false
    public var createdAt: Date = Date()

    public init(name: String) { self.name = name }

    public convenience init(_ food: FoodItem, barcode: String) {
        self.init(name: food.name)
        self.barcode = barcode
        (calories, protein, carbs, fat) = (food.per100.calories, food.per100.protein, food.per100.carbs, food.per100.fat)
        portionGrams = food.portionGrams
        isDrink = food.isDrink
    }

    public var item: FoodItem {
        FoodItem(
            name: name, per100: Nutrition(calories: calories, protein: protein, carbs: carbs, fat: fat),
            portionGrams: max(1, portionGrams), isDrink: isDrink
        )
    }
}

/// One thing in a saved meal. A field that is added later must be optional, or older meals can't be read.
public struct SavedMealPart: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var name: String
    public var isDrink: Bool
    public var grams: Int
    /// 0 when only the calories were typed.
    public var portionGrams: Int
    public var calories: Int
    public var protein: Int
    public var carbs: Int
    public var fat: Int
    public var caloriesPer100: Double
    public var proteinPer100: Double
    public var carbsPer100: Double
    public var fatPer100: Double

    public init(_ meal: Meal) {
        (name, isDrink, grams, portionGrams) = (meal.name, meal.isDrink, meal.grams, meal.portionGrams)
        (calories, protein, carbs, fat) = (meal.calories, meal.protein, meal.carbs, meal.fat)
        (caloriesPer100, proteinPer100) = (meal.caloriesPer100, meal.proteinPer100)
        (carbsPer100, fatPer100) = (meal.carbsPer100, meal.fatPer100)
    }

    public var isWeighed: Bool { portionGrams > 0 }

    /// Changes the amount, and with it the calories.
    public mutating func setGrams(_ grams: Int) {
        let meal = Meal(self, kind: .snack, day: DayKey(Date()))
        meal.setGrams(grams)
        let id = id
        self = SavedMealPart(meal)
        self.id = id
    }
}

extension Meal {
    /// A part of a saved meal, as something that was eaten.
    public convenience init(_ part: SavedMealPart, kind: Kind, day: DayKey) {
        self.init(name: part.name, kind: kind, day: day)
        isDrink = part.isDrink
        (grams, portionGrams) = (part.grams, part.portionGrams)
        (calories, protein, carbs, fat) = (part.calories, part.protein, part.carbs, part.fat)
        (caloriesPer100, proteinPer100) = (part.caloriesPer100, part.proteinPer100)
        (carbsPer100, fatPer100) = (part.carbsPer100, part.fatPer100)
    }
}

/// Things that someone often has together, such as their usual breakfast.
@Model
public final class SavedMeal {
    public var id: UUID = UUID()
    public var name: String = ""
    /// The meal it was saved from, where it is offered again.
    public var kindRaw: String = Meal.Kind.snack.rawValue
    public var parts: [SavedMealPart] = []
    public var createdAt: Date = Date()

    public init(name: String, kind: Meal.Kind, parts: [SavedMealPart]) {
        self.name = name
        kindRaw = kind.rawValue
        self.parts = parts
    }

    public var calories: Int { parts.reduce(0) { $0 + $1.calories } }

    public func meals(kind: Meal.Kind, day: DayKey) -> [Meal] { parts.map { Meal($0, kind: kind, day: day) } }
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
    /// From the iPhone, or from Apple Health.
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
    /// Where it is, see `place`.
    public var placeName: String = ""
    public var placeAddress: String = ""
    public var placeLatitude: Double?
    public var placeLongitude: Double?

    public init(title: String) { self.title = title }
}
