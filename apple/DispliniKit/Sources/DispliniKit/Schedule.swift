import Foundation

public enum RepeatRule: String, CaseIterable, Sendable {
    case daily, weekdays, weekly, biweekly, monthly, yearly
    /// Every so many days, counted from the first day.
    case everyDays
    /// So many days after the last time it was done. There is one open day at a time, which waits until it is done.
    case afterDone

    /// Whether it can fall on more than one day of its week.
    public var picksWeekdays: Bool { self == .weekly || self == .biweekly }

    /// Whether it needs a number of days.
    public var picksInterval: Bool { self == .everyDays || self == .afterDone }
}

/// The days a task falls on.
public struct Schedule: Hashable, Sendable {
    public let start: DayKey
    public let rule: RepeatRule?
    /// The last day it can fall on.
    public let end: DayKey?
    /// Days removed from a repeating task, as `DayKey.string`.
    public let skipped: Set<String>
    /// Limits a repeating schedule to these days, see `DayKey.weekdayIndex`.
    /// Without them, a weekly one falls on the weekday it starts on.
    public let weekdays: Set<Int>?
    /// The number of days for `RepeatRule.picksInterval`.
    public let interval: Int
    /// The days it was done, as `DayKey.string`. Only `RepeatRule.afterDone` needs them.
    public let done: Set<String>
    /// The next day for `RepeatRule.afterDone`, which can be in the past, or nil for any other rule.
    public let due: DayKey?
    /// The day on which that one is still to do: on its own day, and then today until it is done.
    /// Nil for any other rule, and after the last day.
    public let openDay: DayKey?

    public init(
        start: DayKey,
        rule: RepeatRule? = nil,
        end: DayKey? = nil,
        skipped: Set<String> = [],
        weekdays: Set<Int>? = nil,
        interval: Int = 1,
        done: Set<String> = [],
        today: DayKey = DayKey(Date())
    ) {
        self.start = start
        self.rule = rule
        self.end = end
        self.skipped = skipped
        self.weekdays = weekdays
        self.interval = max(interval, 1)
        self.done = done
        guard rule == .afterDone else {
            due = nil
            openDay = nil
            return
        }
        // A removed day counts as done, so the next one comes as long after it.
        // A first day that was moved past the last one wins, because someone picked it.
        let last = done.union(skipped).max().flatMap(DayKey.init)
        let due = last.map { $0 < start ? start : $0.adding(days: max(interval, 1)) } ?? start
        self.due = due
        let open = max(due, today)
        openDay = end.map { open <= $0 } ?? true ? open : nil
    }

    /// Whether it can still be done on `day`. That differs from `occurs` only for `RepeatRule.afterDone`, which
    /// waits from the day it is due, also when the day changes while the app is closed.
    public func isDue(on day: DayKey) -> Bool {
        guard let due else { return occurs(on: day) }
        return day >= due && end.map { day <= $0 } ?? true
    }

    public func occurs(on day: DayKey) -> Bool {
        guard let rule else { return day == start }
        if rule == .afterDone {
            return day == openDay || (done.contains(day.string) && !skipped.contains(day.string))
        }
        guard day >= start, end.map({ day <= $0 }) ?? true, !skipped.contains(day.string) else { return false }
        if let weekdays, !weekdays.contains(day.weekdayIndex) { return false }

        // A task on the 31st moves to the last day of a shorter month.
        let monthDay = min(start.day, DayKey.daysIn(month: day.month, year: day.year))
        switch rule {
        case .daily: return true
        case .weekdays: return day.weekdayIndex < 5
        case .weekly: return weekdays != nil || (day.ordinal - start.ordinal) % 7 == 0
        case .biweekly:
            guard weekdays != nil else { return (day.ordinal - start.ordinal) % 14 == 0 }
            // Counts whole weeks from Monday, so that the days of one week stay together.
            let weeks = ((day.ordinal - day.weekdayIndex) - (start.ordinal - start.weekdayIndex)) / 7
            return weeks % 2 == 0
        case .monthly: return day.day == monthDay
        case .yearly: return day.month == start.month && day.day == monthDay
        case .everyDays: return (day.ordinal - start.ordinal) % interval == 0
        case .afterDone: return false // Handled above.
        }
    }
}
