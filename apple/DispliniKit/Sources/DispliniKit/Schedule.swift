import Foundation

public enum RepeatRule: String, CaseIterable, Sendable {
    case daily, weekdays, weekly, biweekly, monthly, yearly
    /// Some time after it was last done. There is one open day at a time, which waits until it is done.
    case afterDone

    /// Whether it can fall on more than one day of its week.
    public var picksWeekdays: Bool { self == .weekly || self == .biweekly }
}

public enum RepeatUnit: String, CaseIterable, Sendable {
    case day, week, month, year

    /// The most that makes sense to pick.
    public var most: Int { self == .day ? 365 : 99 }
}

extension DayKey {
    public func adding(_ count: Int, _ unit: RepeatUnit) -> DayKey {
        switch unit {
        case .day: adding(days: count)
        case .week: adding(days: count * 7)
        case .month: adding(months: count)
        case .year: adding(months: count * 12)
        }
    }
}

/// How something repeats, the way people pick it: every so many days, weeks, months or years.
///
/// `RepeatRule.weekdays` and `.biweekly` are older ways to store what this calls every week and every 2 weeks.
public struct RepeatChoice: Equatable, Sendable {
    public enum Kind: CaseIterable, Sendable { case never, regular, afterDone }

    public var kind: Kind
    public var count: Int { didSet { count = min(max(count, 1), unit.most) } }
    public var unit: RepeatUnit { didSet { count = min(count, unit.most) } }
    /// The days of the week for every so many weeks, or empty for the weekday of the first day.
    public var weekdays: [Int]

    public init(rule: RepeatRule? = nil, interval: Int = 1, afterDoneUnit: RepeatUnit = .day, weekdays: [Int] = []) {
        kind = rule == nil ? .never : rule == .afterDone ? .afterDone : .regular
        unit = switch rule {
        case nil, .daily: .day
        case .weekdays, .weekly, .biweekly: .week
        case .monthly: .month
        case .yearly: .year
        case .afterDone: afterDoneUnit
        }
        count = rule == .biweekly ? 2 : rule == .weekdays ? 1 : max(interval, 1)
        self.weekdays = rule == .weekdays ? Array(0..<5) : rule?.picksWeekdays ?? false ? weekdays.sorted() : []
    }

    /// Whether it can fall on more than one day of its week.
    public var picksWeekdays: Bool { kind == .regular && unit == .week }

    /// What to store. Keeps an older rule that means the same, because a new one forgets the removed days.
    public func rule(instead old: RepeatRule?) -> RepeatRule? {
        switch kind {
        case .never: return nil
        case .afterDone: return .afterDone
        case .regular: break
        }
        switch unit {
        case .day: return .daily
        case .week:
            if old == .weekdays, count == 1, weekdays.sorted() == Array(0..<5) { return .weekdays }
            return old == .biweekly && count == 2 ? .biweekly : .weekly
        case .month: return .monthly
        case .year: return .yearly
        }
    }

    /// The first day from `day` on that fits. Otherwise something would not show on its own first day.
    public func firstDay(from day: DayKey) -> DayKey {
        guard picksWeekdays, !weekdays.isEmpty else { return day }
        return (0..<7).lazy.map { day.adding(days: $0) }.first { weekdays.contains($0.weekdayIndex) } ?? day
    }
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
    /// Every so many days, weeks, months or years. `RepeatRule.weekdays` and `.biweekly` don't use it.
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
        afterDoneUnit: RepeatUnit = .day,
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
        let due = last.map { $0 < start ? start : $0.adding(max(interval, 1), afterDoneUnit) } ?? start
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
        case .daily: return (day.ordinal - start.ordinal) % interval == 0
        case .weekdays: return day.weekdayIndex < 5
        case .weekly, .biweekly:
            let interval = rule == .biweekly ? 2 : interval
            guard weekdays != nil else { return (day.ordinal - start.ordinal) % (7 * interval) == 0 }
            // Counts whole weeks from Monday, so that the days of one week stay together.
            let weeks = ((day.ordinal - day.weekdayIndex) - (start.ordinal - start.weekdayIndex)) / 7
            return weeks % interval == 0
        case .monthly:
            let months = (day.year - start.year) * 12 + day.month - start.month
            return day.day == monthDay && months % interval == 0
        case .yearly:
            return day.month == start.month && day.day == monthDay && (day.year - start.year) % interval == 0
        case .afterDone: return false // Handled above.
        }
    }

    /// The first time from `day` on. Nil when there is none left, or only after very many removed days.
    public func next(from day: DayKey) -> DayKey? {
        if rule == nil { return start >= day ? start : nil }
        if rule == .afterDone { return openDay.flatMap { $0 >= day ? $0 : nil } }
        let first = max(day, start)
        if rule == .monthly || rule == .yearly {
            // Goes from one time to the next, because years of days take long to go through.
            let step = interval * (rule == .yearly ? 12 : 1)
            let passed = ((first.year - start.year) * 12 + first.month - start.month) / step
            return (passed..<(passed + 50)).lazy.map { start.adding(months: $0 * step) }
                .first { $0 >= first && occurs(on: $0) }
        }
        return (0...max(366, interval * 14)).lazy.map { first.adding(days: $0) }.first(where: occurs)
    }
}
