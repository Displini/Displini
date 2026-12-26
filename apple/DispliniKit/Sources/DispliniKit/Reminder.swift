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

public enum Reminder {
    /// Choices offered when adding a task, in minutes before it starts.
    public static let leadTimes = [0, 5, 15, 30, 60, 1440]
    /// iOS keeps at most 64 waiting alerts for each app. Frequent ones, such as drinking water,
    /// have their own share, so that they can't push out a task or a medication.
    public static let alertLimit = 40
    public static let nudgeLimit = 20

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
    public static func nextAlerts(
        for sources: [AlertSource],
        after now: WallTime,
        limit: Int = alertLimit
    ) -> [PlannedAlert] {
        let yearAhead = (0...366).map { now.day.adding(days: $0) }
        var alerts: [PlannedAlert] = []

        for source in sources {
            let days = source.schedule.rule == nil ? [source.schedule.start] : yearAhead
            var found = 0
            for day in days where found < limit {
                guard source.schedule.occurs(on: day), !source.doneDays.contains(day.string) else { continue }
                let time = fireTime(day: day, startMinute: source.startMinute, minutesBefore: source.minutesBefore)
                guard time > now else { continue }
                alerts.append(PlannedAlert(sourceID: source.id, day: day, time: time))
                found += 1
            }
        }
        return Array(alerts.sorted { ($0.time, $0.id) < ($1.time, $1.id) }.prefix(limit))
    }
}
