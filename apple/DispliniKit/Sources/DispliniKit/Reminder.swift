import Foundation

/// A time on the clock, with no time zone, so a 9:00 task alerts at 9:00 wherever someone is.
public struct WallTime: Hashable, Comparable, Sendable {
    public let day: DayKey
    /// Minutes after midnight.
    public let minute: Int

    public init(day: DayKey, minute: Int) {
        self.day = day
        self.minute = minute
    }

    public var components: DateComponents {
        DateComponents(year: day.year, month: day.month, day: day.day, hour: minute / 60, minute: minute % 60)
    }

    public func adding(minutes: Int) -> WallTime {
        Reminder.fireTime(day: day, startMinute: minute + minutes, minutesBefore: 0)
    }

    public static func < (lhs: WallTime, rhs: WallTime) -> Bool {
        (lhs.day, lhs.minute) < (rhs.day, rhs.minute)
    }
}

/// A task that wants alerts.
public struct AlertSource: Sendable {
    public let id: String
    public let schedule: Schedule
    public let startMinute: Int
    public let minutesBefore: Int
    /// Days on which the task is already done, as `DayKey.string`.
    public let doneDays: Set<String>

    public init(id: String, schedule: Schedule, startMinute: Int, minutesBefore: Int, doneDays: Set<String>) {
        self.id = id
        self.schedule = schedule
        self.startMinute = startMinute
        self.minutesBefore = minutesBefore
        self.doneDays = doneDays
    }
}

public struct PlannedAlert: Hashable, Sendable {
    public let sourceID: String
    public let day: DayKey
    public let time: WallTime

    public var id: String { "\(sourceID)@\(day.string)" }
}

/// An alert that someone put off. Kept until it goes off again.
public struct Snooze: Codable, Hashable, Sendable {
    public let sourceID: String
    /// The day of the task, as `DayKey.string`.
    public let day: String
    /// When the task started at that moment. It no longer counts once the task has another time.
    public let startMinute: Int
    private let untilDay: String
    private let untilMinute: Int

    public init(sourceID: String, day: String, startMinute: Int, until: WallTime) {
        self.sourceID = sourceID
        self.day = day
        self.startMinute = startMinute
        untilDay = until.day.string
        untilMinute = until.minute
    }

    public var until: WallTime? { DayKey(untilDay).map { WallTime(day: $0, minute: untilMinute) } }

    /// Adds one, in place of an earlier one for the same alert, and drops those that already went off.
    public static func adding(_ new: Snooze, to snoozes: [Snooze], now: WallTime) -> [Snooze] {
        snoozes.filter { snooze in
            (snooze.sourceID, snooze.day) != (new.sourceID, new.day) && snooze.until.map { $0 > now } ?? false
        } + [new]
    }
}

public enum Reminder {
    /// Choices offered when adding a task, in minutes before it starts.
    public static let leadTimes = [0, 5, 15, 30, 60, 1440]
    /// iOS keeps at most 64 waiting alerts for each app. Frequent ones, such as drinking water,
    /// have their own share, so that they can't push out a task or a medication.
    public static let alertLimit = 40
    public static let nudgeLimit = 20
    /// Choices on the alert itself, in minutes from now.
    public static let snoozeTimes = [10, 60]

    public static func fireTime(day: DayKey, startMinute: Int, minutesBefore: Int) -> WallTime {
        var fireDay = day
        var minute = startMinute - minutesBefore
        while minute < 0 {
            fireDay = fireDay.adding(days: -1)
            minute += Timeline.minutesPerDay
        }
        // A bedtime after midnight counts on from the evening before.
        while minute >= Timeline.minutesPerDay {
            fireDay = fireDay.adding(days: 1)
            minute -= Timeline.minutesPerDay
        }
        return WallTime(day: fireDay, minute: minute)
    }

    /// The soonest alerts across all tasks. Repeating tasks are looked up one year ahead.
    /// A snoozed one comes back only while its task is still there, at the same time, and not done.
    public static func nextAlerts(
        for sources: [AlertSource],
        after now: WallTime,
        snoozed: [Snooze] = [],
        limit: Int = alertLimit
    ) -> [PlannedAlert] {
        let yearAhead = (0...366).map { now.day.adding(days: $0) }
        let snoozes = Dictionary(grouping: snoozed, by: \.sourceID)
        var alerts: [PlannedAlert] = []

        for source in sources {
            var snoozedDays: Set<String> = []
            for snooze in snoozes[source.id] ?? [] where snooze.startMinute == source.startMinute {
                guard let day = DayKey(snooze.day), let until = snooze.until, until > now,
                      source.schedule.occurs(on: day), !source.doneDays.contains(snooze.day),
                      snoozedDays.insert(snooze.day).inserted else { continue }
                alerts.append(PlannedAlert(sourceID: source.id, day: day, time: until))
            }
            let days = source.schedule.rule == nil ? [source.schedule.start] : yearAhead
            var found = 0
            for day in days where found < limit {
                guard source.schedule.occurs(on: day), !source.doneDays.contains(day.string),
                      !snoozedDays.contains(day.string) else { continue }
                let time = fireTime(day: day, startMinute: source.startMinute, minutesBefore: source.minutesBefore)
                guard time > now else { continue }
                alerts.append(PlannedAlert(sourceID: source.id, day: day, time: time))
                found += 1
            }
        }
        return Array(alerts.sorted { ($0.time, $0.id) < ($1.time, $1.id) }.prefix(limit))
    }

    /// The first days from `today` on with all-day tasks that aren't done yet, important ones first.
    /// Looks one year ahead, like `nextAlerts`.
    public static func allDayTasks(
        _ tasks: [PlannerTask], from today: DayKey, limit: Int = alertLimit
    ) -> [(day: DayKey, tasks: [PlannerTask])] {
        let allDay = tasks.filter { $0.startMinute == nil && $0.day != nil }
        let once = Dictionary(grouping: allDay.filter { $0.repeatRule == nil && $0.completedAt == nil }, by: \.dayString)
        let repeating = allDay.filter { $0.repeatRule != nil }.compactMap { task in
            task.schedule.map { (task: task, schedule: $0, doneDays: Set(task.completedDays)) }
        }
        guard !once.isEmpty || !repeating.isEmpty else { return [] }

        var found: [(day: DayKey, tasks: [PlannerTask])] = []
        for offset in 0...366 where found.count < limit {
            let day = today.adding(days: offset), key = day.string
            let onDay = (once[key] ?? [])
                + repeating.filter { $0.schedule.occurs(on: day) && !$0.doneDays.contains(key) }.map(\.task)
            guard !onDay.isEmpty else { continue }
            found.append((day, onDay.sorted {
                $0.isImportant == $1.isImportant ? $0.createdAt < $1.createdAt : $0.isImportant
            }))
        }
        return found
    }
}
