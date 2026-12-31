import Foundation

/// How far one page of the calendar goes.
public enum CalendarStep: Hashable, Sendable {
    case day, threeDays, week, month

    public func moving(_ day: DayKey, by pages: Int) -> DayKey {
        switch self {
        case .day: day.adding(days: pages)
        case .threeDays: day.adding(days: pages * 3)
        case .week: day.adding(days: pages * 7)
        case .month: day.adding(months: pages)
        }
    }

    /// How many pages lie between two days, or nil when no page starts with the second one.
    public func pages(from anchor: DayKey, to day: DayKey, calendar: Calendar = .current) -> Int? {
        switch self {
        case .day:
            return day.ordinal - anchor.ordinal
        case .threeDays:
            let days = day.ordinal - anchor.ordinal
            return days.isMultiple(of: 3) ? days / 3 : nil
        case .week:
            return (day.week(calendar: calendar)[0].ordinal - anchor.week(calendar: calendar)[0].ordinal) / 7
        case .month:
            return (day.year - anchor.year) * 12 + day.month - anchor.month
        }
    }
}
