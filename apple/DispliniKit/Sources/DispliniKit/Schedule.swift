import Foundation

public enum RepeatRule: String, CaseIterable, Sendable {
    case daily, weekdays, weekly, biweekly, monthly, yearly

    /// Whether it can fall on more than one day of its week.
    public var picksWeekdays: Bool { self == .weekly || self == .biweekly }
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

    public init(
        start: DayKey,
        rule: RepeatRule? = nil,
        end: DayKey? = nil,
        skipped: Set<String> = [],
        weekdays: Set<Int>? = nil
    ) {
        self.start = start
        self.rule = rule
        self.end = end
        self.skipped = skipped
        self.weekdays = weekdays
    }

    public func occurs(on day: DayKey) -> Bool {
        guard let rule else { return day == start }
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
        }
    }
}
