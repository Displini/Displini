import Foundation

public enum RepeatRule: String, CaseIterable, Sendable {
    case daily, weekdays, weekly, monthly, yearly
}

/// The days a task falls on.
public struct Schedule: Hashable, Sendable {
    public let start: DayKey
    public let rule: RepeatRule?
    /// The last day it can fall on.
    public let end: DayKey?
    /// Days removed from a repeating task, as `DayKey.string`.
    public let skipped: Set<String>

    public init(start: DayKey, rule: RepeatRule? = nil, end: DayKey? = nil, skipped: Set<String> = []) {
        self.start = start
        self.rule = rule
        self.end = end
        self.skipped = skipped
    }

    public func occurs(on day: DayKey) -> Bool {
        guard let rule else { return day == start }
        guard day >= start, end.map({ day <= $0 }) ?? true, !skipped.contains(day.string) else { return false }

        // A task on the 31st moves to the last day of a shorter month.
        let monthDay = min(start.day, DayKey.daysIn(month: day.month, year: day.year))
        switch rule {
        case .daily: return true
        case .weekdays: return day.weekdayIndex < 5
        case .weekly: return (day.ordinal - start.ordinal) % 7 == 0
        case .monthly: return day.day == monthDay
        case .yearly: return day.month == start.month && day.day == monthDay
        }
    }
}
