import Foundation

/// What the widgets show. The app writes it after every change, because a widget can't open the task database.
public struct WidgetSummary: Codable, Hashable, Sendable {
    /// Today and the days after it, so that a widget stays right while the app is closed.
    public var days: [WidgetDay]
    /// Things to do without a day, and unfinished ones from earlier days.
    public var reminders: [WidgetEntry]
    /// The days of this month and the next with something planned, see `DayKey.string`.
    public var busyDays: [String]
    /// `Calendar.firstWeekday`, or 0 to follow the device.
    public var firstWeekday: Int
    public var water: WidgetWater
    public var food: WidgetFood
    /// Nil until a period was logged.
    public var cycle: WidgetCycle?
    /// The last day something was written in the journal, or empty.
    public var journalDay: String
    public var colors: WidgetColors

    public init(
        days: [WidgetDay], reminders: [WidgetEntry] = [], busyDays: [String] = [], firstWeekday: Int = 0,
        water: WidgetWater, food: WidgetFood, cycle: WidgetCycle? = nil, journalDay: String = "", colors: WidgetColors
    ) {
        self.days = days
        self.reminders = reminders
        self.busyDays = busyDays
        self.firstWeekday = firstWeekday
        self.water = water
        self.food = food
        self.cycle = cycle
        self.journalDay = journalDay
        self.colors = colors
    }

    public func day(_ day: DayKey) -> WidgetDay? {
        days.first { $0.day == day.string }
    }

    /// This summary with what someone did in a widget since the app wrote it.
    public func applying(_ changes: [WidgetChange]) -> WidgetSummary {
        var result = self
        for change in changes {
            switch change.action {
            case .setDone(let done, let entryID, let day):
                result.reminders.setDone(done, id: entryID)
                guard let index = result.days.firstIndex(where: { $0.day == day }) else { continue }
                result.days[index].entries.setDone(done, id: entryID)
                result.days[index].doses.setDone(done, id: entryID)
                result.days[index].calendar.setDone(done, id: entryID)
            case .drink(let ml, let day):
                result.water.ml = result.water.ml(on: day) + ml
                result.water.day = day
            }
        }
        return result
    }
}

private extension [WidgetEntry] {
    mutating func setDone(_ done: Bool, id: String) {
        for index in indices where self[index].id == id { self[index].isDone = done }
    }
}

public struct WidgetDay: Codable, Hashable, Sendable {
    /// See `DayKey.string`.
    public var day: String
    /// What To Do shows, without medication.
    public var entries: [WidgetEntry]
    /// Medication. The Today widget only counts it, because anyone can see a home screen. Its names are for the
    /// Medication widget, which someone adds on purpose.
    public var doses: [WidgetEntry]
    /// What the Calendar tab shows.
    public var calendar: [WidgetEntry]
    /// The journal's question for this day.
    public var prompt: String

    public init(
        day: String, entries: [WidgetEntry], doses: [WidgetEntry] = [], calendar: [WidgetEntry] = [], prompt: String = ""
    ) {
        self.day = day
        self.entries = entries
        self.doses = doses
        self.calendar = calendar
        self.prompt = prompt
    }

    public var done: Int { (entries + doses).filter { $0.isCheckable && $0.isDone }.count }
    public var total: Int { (entries + doses).filter(\.isCheckable).count }

    /// The minutes after `minute` at which a widget changes by itself.
    public func turningPoints(after minute: Int) -> [Int] {
        let all = (entries + doses + calendar).flatMap { entry in entry.start.map { [$0, entry.end ?? $0] } ?? [] }
        return Set(all).filter { $0 > minute && $0 < Timeline.minutesPerDay }.sorted()
    }
}

extension [WidgetEntry] {

    /// What matters most at `minute` first: what is going on or still to come, then the whole day, then what was
    /// missed, and last what is done. An appointment that is over is left out.
    public func agenda(at minute: Int) -> [WidgetEntry] {
        func rank(_ entry: WidgetEntry) -> Int? {
            if entry.isCheckable, entry.isDone { return 3 }
            guard entry.start != nil else { return 1 }
            if !entry.isOver(at: minute) { return 0 }
            return entry.isCheckable ? 2 : nil
        }
        return self
            .compactMap { entry in rank(entry).map { (rank: $0, entry: entry) } }
            .sorted { ($0.rank, $0.entry.start ?? 0, $0.entry.id) < ($1.rank, $1.entry.start ?? 0, $1.entry.id) }
            .map(\.entry)
    }

    /// What a calendar shows on one day: the whole day first, and nothing that is over.
    public func schedule(after minute: Int) -> [WidgetEntry] {
        filter { !$0.isOver(at: minute) }.sorted { ($0.start ?? -1, $0.id) < ($1.start ?? -1, $1.id) }
    }
}

/// A task, appointment, or something from a tracker, on one day.
public struct WidgetEntry: Codable, Hashable, Identifiable, Sendable {
    /// The id of the `PlannerTask`, or of the tracker's item.
    public var id: String
    public var title: String
    /// Empty for a calendar event.
    public var emoji: String
    public var colorHex: String
    /// Minutes after midnight, or nil for the whole day.
    public var start: Int?
    public var duration: Int
    public var isCheckable: Bool
    public var isDone: Bool
    /// The earlier day a reminder was planned on, see `DayKey.string`.
    public var missedDay: String?

    public init(
        id: String, title: String, emoji: String, colorHex: String,
        start: Int?, duration: Int, isCheckable: Bool, isDone: Bool, missedDay: String? = nil
    ) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.colorHex = colorHex
        self.start = start
        self.duration = duration
        self.isCheckable = isCheckable
        self.isDone = isDone
        self.missedDay = missedDay
    }

    /// Something without a length still lasts a minute, or it would be over when it starts.
    var end: Int? { start.map { $0 + max(1, duration) } }

    public func isOver(at minute: Int) -> Bool { end.map { $0 <= minute } ?? false }

    public func isGoingOn(at minute: Int) -> Bool { (start.map { $0 <= minute } ?? false) && !isOver(at: minute) }
}

public struct WidgetWater: Codable, Hashable, Sendable {
    /// The day `ml` was drunk on, see `DayKey.string`.
    public var day: String
    public var ml: Int
    public var goalMl: Int
    public var unit: WaterUnit

    public init(day: String, ml: Int, goalMl: Int, unit: WaterUnit) {
        self.day = day
        self.ml = ml
        self.goalMl = goalMl
        self.unit = unit
    }

    /// A new day starts at zero, also when the app was not opened yet.
    public func ml(on day: String) -> Int { self.day == day ? ml : 0 }
}

public struct WidgetFood: Codable, Hashable, Sendable {
    /// The day it was eaten on, see `DayKey.string`.
    public var day: String
    public var calories: Int
    public var calorieGoal: Int
    /// In grams.
    public var protein: Int
    public var proteinGoal: Int

    public init(day: String, calories: Int, calorieGoal: Int, protein: Int, proteinGoal: Int) {
        self.day = day
        self.calories = calories
        self.calorieGoal = calorieGoal
        self.protein = protein
        self.proteinGoal = proteinGoal
    }

    /// A new day starts at zero, also when the app was not opened yet.
    public func on(_ day: String) -> WidgetFood {
        self.day == day
            ? self : WidgetFood(day: day, calories: 0, calorieGoal: calorieGoal, protein: 0, proteinGoal: proteinGoal)
    }
}

/// Enough to tell the day of the cycle while the app is closed. The days are `DayKey.string`.
public struct WidgetCycle: Codable, Hashable, Sendable {
    public var lastStart: String
    public var nextStart: String

    public init(lastStart: String, nextStart: String) {
        self.lastStart = lastStart
        self.nextStart = nextStart
    }

    /// Where 1 is the first day of the period.
    public func cycleDay(on day: DayKey) -> Int? {
        DayKey(lastStart).map { day.ordinal - $0.ordinal + 1 }
    }

    /// Below zero when the period is later than expected.
    public func daysLeft(on day: DayKey) -> Int? {
        DayKey(nextStart).map { $0.ordinal - day.ordinal }
    }
}

/// The accent colour, as six hexadecimal digits for a light and a dark widget.
public struct WidgetColors: Codable, Hashable, Sendable {
    public struct Shade: Codable, Hashable, Sendable {
        public var fill: String
        /// Text and symbols on `fill`.
        public var onFill: String

        public init(fill: String, onFill: String) {
            self.fill = fill
            self.onFill = onFill
        }
    }

    public var light: Shade
    public var dark: Shade

    public init(light: Shade, dark: Shade) {
        self.light = light
        self.dark = dark
    }

    public static let standard = WidgetColors(
        light: Shade(fill: "30C4FF", onFill: "000000"), dark: Shade(fill: "30C4FF", onFill: "000000")
    )
}

/// Something someone did in a widget. The app carries it out the next time it opens.
public struct WidgetChange: Codable, Hashable, Identifiable, Sendable {
    public enum Action: Codable, Hashable, Sendable {
        case setDone(Bool, entryID: String, day: String)
        case drink(ml: Int, day: String)
    }

    public var id: UUID
    public var createdAt: Date
    public var action: Action

    public init(id: UUID = UUID(), createdAt: Date = Date(), action: Action) {
        self.id = id
        self.createdAt = createdAt
        self.action = action
    }
}

/// Where a tap on a widget leads.
public enum WidgetLink: String, CaseIterable, Sendable {
    case today, reminders, calendar, assistant
    /// A new task, and a new reminder.
    case add, addReminder
    case water, food, medication, cycle, journal

    public init?(_ url: URL) {
        guard url.scheme == "displini", let name = url.host(),
              let link = Self.allCases.first(where: { $0.rawValue.lowercased() == name.lowercased() }) else { return nil }
        self = link
    }

    public var url: URL { URL(string: "displini://\(rawValue)")! }
}
