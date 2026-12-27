import Foundation

/// What the widgets show. The app writes it after every change, because a widget can't open the task database.
public struct WidgetSummary: Codable, Hashable, Sendable {
    /// Today and the days after it, so that a widget stays right while the app is closed.
    public var days: [WidgetDay]
    public var water: WidgetWater
    public var colors: WidgetColors

    public init(days: [WidgetDay], water: WidgetWater, colors: WidgetColors) {
        self.days = days
        self.water = water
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
                guard let dayIndex = result.days.firstIndex(where: { $0.day == day }),
                      let index = result.days[dayIndex].entries.firstIndex(where: { $0.id == entryID }) else { continue }
                result.days[dayIndex].entries[index].isDone = done
            case .drink(let ml, let day):
                result.water.ml = result.water.ml(on: day) + ml
                result.water.day = day
            }
        }
        return result
    }
}

public struct WidgetDay: Codable, Hashable, Sendable {
    /// See `DayKey.string`.
    public var day: String
    public var entries: [WidgetEntry]
    /// Counted in the day's progress, but not shown because anyone can see a widget. This is medication.
    public var hiddenDone: Int
    public var hiddenTotal: Int

    public init(day: String, entries: [WidgetEntry], hiddenDone: Int = 0, hiddenTotal: Int = 0) {
        self.day = day
        self.entries = entries
        self.hiddenDone = hiddenDone
        self.hiddenTotal = hiddenTotal
    }

    public var done: Int { hiddenDone + entries.filter { $0.isCheckable && $0.isDone }.count }
    public var total: Int { hiddenTotal + entries.filter(\.isCheckable).count }

    /// What matters most at `minute` first: what is going on or still to come, then the whole day, then what was
    /// missed, and last what is done. An appointment that is over is left out.
    public func agenda(at minute: Int) -> [WidgetEntry] {
        func rank(_ entry: WidgetEntry) -> Int? {
            if entry.isCheckable, entry.isDone { return 3 }
            guard entry.start != nil else { return 1 }
            if !entry.isOver(at: minute) { return 0 }
            return entry.isCheckable ? 2 : nil
        }
        return entries
            .compactMap { entry in rank(entry).map { (rank: $0, entry: entry) } }
            .sorted { ($0.rank, $0.entry.start ?? 0, $0.entry.id) < ($1.rank, $1.entry.start ?? 0, $1.entry.id) }
            .map(\.entry)
    }

    /// The minutes after `minute` at which the agenda changes by itself.
    public func turningPoints(after minute: Int) -> [Int] {
        let all = entries.flatMap { entry in entry.start.map { [$0, entry.end ?? $0] } ?? [] }
        return Set(all).filter { $0 > minute && $0 < Timeline.minutesPerDay }.sorted()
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

    public init(
        id: String, title: String, emoji: String, colorHex: String,
        start: Int?, duration: Int, isCheckable: Bool, isDone: Bool
    ) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.colorHex = colorHex
        self.start = start
        self.duration = duration
        self.isCheckable = isCheckable
        self.isDone = isDone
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
public enum WidgetLink: String, Sendable {
    case today, add, water

    public init?(_ url: URL) {
        guard url.scheme == "displini", let host = url.host() else { return nil }
        self.init(rawValue: host)
    }

    public var url: URL { URL(string: "displini://\(rawValue)")! }
}
