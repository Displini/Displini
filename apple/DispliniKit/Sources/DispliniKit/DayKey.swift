import Foundation

/// A calendar day with no time zone attached.
///
/// Tasks belong to "26 December", not to an instant, so they stay on the same
/// day when someone travels or the clocks change.
public struct DayKey: Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar = .current) {
        let parts = Self.gregorian(matching: calendar).dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Reads a stored key such as `2026-12-26`.
    public init?(_ string: String) {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    /// A sortable form, used for storage.
    public var string: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Noon on this day, which exists in every time zone on every day of the year.
    public func date(calendar: Calendar = .current) -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: 12)
        return Self.gregorian(matching: calendar).date(from: components) ?? .distantPast
    }

    public func adding(days: Int, calendar: Calendar = .current) -> DayKey {
        let gregorian = Self.gregorian(matching: calendar)
        let moved = gregorian.date(byAdding: .day, value: days, to: date(calendar: calendar))
        return DayKey(moved ?? date(calendar: calendar), calendar: calendar)
    }

    /// The seven days of the week that contains this day.
    public func week(calendar: Calendar = .current) -> [DayKey] {
        let weekday = Self.gregorian(matching: calendar).component(.weekday, from: date(calendar: calendar))
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        return (0..<7).map { adding(days: $0 - offset, calendar: calendar) }
    }

    /// The seven days that contain this day, in weeks counted from `center`, which is the middle day of its own week.
    public func week(centeredOn center: DayKey) -> [DayKey] {
        let offset = ((ordinal - center.ordinal + 3) % 7 + 7) % 7
        return (0..<7).map { adding(days: $0 - offset) }
    }

    /// Every day shown on a month page, in whole weeks.
    public func monthGrid(calendar: Calendar = .current) -> [DayKey] {
        let first = DayKey(year: year, month: month, day: 1)
        let last = DayKey(year: year, month: month, day: Self.daysIn(month: month, year: year))
        let start = first.week(calendar: calendar)[0]
        let end = last.week(calendar: calendar)[6]
        return (0...(end.ordinal - start.ordinal)).map { start.adding(days: $0, calendar: calendar) }
    }

    /// The same day in another month, or that month's last day if it is shorter.
    public func adding(months: Int) -> DayKey {
        let index = year * 12 + (month - 1) + months
        let newYear = index / 12, newMonth = index % 12 + 1
        return DayKey(year: newYear, month: newMonth, day: min(day, Self.daysIn(month: newMonth, year: newYear)))
    }

    static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2: (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    /// Counts days from a fixed point, so distances need no calendar.
    public var ordinal: Int {
        let shiftedYear = month > 2 ? year : year - 1
        let shiftedMonth = (month + 9) % 12
        return 365 * shiftedYear + shiftedYear / 4 - shiftedYear / 100 + shiftedYear / 400
            + (153 * shiftedMonth + 2) / 5 + day
    }

    /// 0 is Monday and 6 is Sunday.
    public var weekdayIndex: Int { (ordinal + 1) % 7 }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    /// Stored keys are always Gregorian, whichever calendar the device displays.
    private static func gregorian(matching calendar: Calendar) -> Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }
}
