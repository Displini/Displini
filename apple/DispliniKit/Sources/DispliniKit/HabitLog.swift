import Foundation

/// How often someone wants to do a habit, from a certain day on.
///
/// Every change of mind adds a new one, so that earlier days are still judged by what was agreed then.
/// It is stored in a list, so a field added later must be optional.
public struct HabitPlan: Codable, Hashable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        /// On certain days of the week.
        case weekdays
        /// A number of days each week, whichever they are.
        case perWeek
        /// Once in every so many days, weeks, months or years.
        case every
    }

    public enum Unit: String, CaseIterable, Sendable {
        case day, week, month, year
    }

    /// The first day it counts for, see `DayKey.string`.
    var from = ""
    private var kindRaw = Kind.weekdays.rawValue
    /// For `Kind.weekdays`, see `DayKey.weekdayIndex`.
    public var weekdays = Array(0..<7)
    /// For `Kind.perWeek`.
    public var times = 3
    /// For `Kind.every`, with `unit`.
    public var interval = 2
    private var unitRaw = Unit.day.rawValue

    public init(kind: Kind = .weekdays) { kindRaw = kind.rawValue }

    public var kind: Kind {
        get { Kind(rawValue: kindRaw) ?? .weekdays }
        set { kindRaw = newValue.rawValue }
    }

    public var unit: Unit {
        get { Unit(rawValue: unitRaw) ?? .day }
        set { unitRaw = newValue.rawValue }
    }

    /// Whether both ask for the same. What belongs to another kind doesn't matter.
    public func asksTheSame(as other: HabitPlan) -> Bool {
        guard kind == other.kind else { return false }
        return switch kind {
        case .weekdays: Set(weekdays) == Set(other.weekdays)
        case .perWeek: times == other.times
        case .every: interval == other.interval && unit == other.unit
        }
    }
}

public struct HabitStreak: Hashable, Sendable {
    /// In days for `HabitPlan.Kind.weekdays`, in weeks for `perWeek`, and in times for `every`.
    public var current = 0
    public var best = 0
}

/// What is known about a habit, to work out its days and its streak.
///
/// A streak is kind: it only breaks when a day was asked for and missed. Rest days and breaks don't count against it,
/// today is open until it is over, and a day that is filled in later counts like any other.
public struct HabitLog: Sendable {
    public struct Progress: Hashable, Sendable {
        public var count: Int
        /// The goal of that day. A higher one later doesn't undo it.
        public var goal: Int
        public var isDone: Bool { count >= goal }
    }

    public enum DayState: Hashable, Sendable {
        /// Before the start, in the future, or a day on which nothing was asked.
        case free
        case paused, open, missed, done
    }

    /// Days in which something has to be done a number of times. One day, a week, or longer.
    private struct Period {
        var first: Int
        var last: Int
        var target: Int
        /// Cut short by the start or by a new plan, so it can't be missed.
        var isPartial = false
    }

    private let start: Int
    private let plans: [(from: Int, plan: HabitPlan)]
    private let pauses: [ClosedRange<Int>]
    private let progress: [Int: Progress]
    private let weekStart: Int
    private let today: Int

    /// - Parameters:
    ///   - pauses: As `from/to`, without the last part when it is still going on.
    ///   - entries: As `day@count/goal`.
    ///   - weekStart: The first day of someone's week, see `DayKey.weekdayIndex`.
    init(start: DayKey, plans: [HabitPlan], pauses: [String], entries: [String], weekStart: Int, today: DayKey) {
        self.start = start.ordinal
        self.weekStart = weekStart
        self.today = today.ordinal
        // The first plan counts from the start, also when that is moved.
        let listed = plans.isEmpty ? [HabitPlan()] : plans
        self.plans = listed.enumerated().map { index, plan in
            (index == 0 ? start.ordinal : DayKey(plan.from)?.ordinal ?? start.ordinal, plan)
        }
        self.pauses = pauses.compactMap { text in
            let parts = text.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            guard let from = DayKey(parts[0])?.ordinal else { return nil }
            let to = parts.count > 1 ? DayKey(parts[1])?.ordinal ?? .max : .max
            return from <= to ? from...to : nil
        }
        progress = entries.reduce(into: [:]) { result, entry in
            guard let (day, progress) = Self.read(entry) else { return }
            result[day.ordinal] = progress
        }
    }

    static func read(_ entry: String) -> (day: DayKey, progress: Progress)? {
        let parts = entry.split(separator: "@")
        guard parts.count == 2, let day = DayKey(String(parts[0])) else { return nil }
        let numbers = parts[1].split(separator: "/").compactMap { Int($0) }
        guard numbers.count == 2 else { return nil }
        return (day, Progress(count: numbers[0], goal: max(numbers[1], 1)))
    }

    static func entry(_ progress: Progress, on day: DayKey) -> String {
        "\(day.string)@\(progress.count)/\(progress.goal)"
    }

    // MARK: Days

    public func progress(on day: DayKey) -> Progress? { progress[day.ordinal] }

    public func isDone(on day: DayKey) -> Bool { isDone(day.ordinal) }

    private func isDone(_ day: Int) -> Bool { progress[day]?.isDone ?? false }

    private func isPaused(_ day: Int) -> Bool { pauses.contains { $0.contains(day) } }

    private func done(in days: ClosedRange<Int>) -> Int { days.reduce(0) { $0 + (isDone($1) ? 1 : 0) } }

    /// How many days it was done on.
    public var total: Int { progress.values.filter(\.isDone).count }

    /// Whether it belongs on To Do: it is asked for and not done yet, or something was done on this very day.
    public func isShown(on day: DayKey) -> Bool {
        let day = day.ordinal
        if progress[day] != nil { return true }
        guard day >= start, !isPaused(day), let period = period(containing: day) else { return false }
        // What may be done on any day of a longer time waits on today, and doesn't fill up all days after it.
        if plan(on: day).kind == .every, day > today, day != period.first { return false }
        return day == period.first || done(in: period.first...(day - 1)) < period.target
    }

    public func state(on day: DayKey) -> DayState {
        let day = day.ordinal
        if isDone(day) { return .done }
        guard day >= start, day <= today else { return .free }
        if isPaused(day) { return .paused }
        guard let period = period(containing: day) else { return .free }
        if day == today { return done(in: period.first...day) < period.target ? .open : .free }
        return plan(on: day).kind == .weekdays ? .missed : .free
    }

    /// The next days to remind someone on, from today. Only as far as a year ahead.
    public func alertDays(limit: Int) -> [DayKey] {
        var days: [DayKey] = []
        for day in max(start, today)...max(start, today) + 366 where days.count < limit {
            guard !isPaused(day), !isDone(day), let period = period(containing: day) else { continue }
            if plan(on: day).kind == .every, day != period.first { continue }
            if done(in: period.first...day) < period.target { days.append(DayKey(ordinal: day)) }
        }
        return days
    }

    // MARK: Streak

    public var streak: HabitStreak {
        var streak = HabitStreak()
        var kind = plan(on: start).kind
        var day = start
        while day <= today {
            let plan = plan(on: day)
            if plan.kind != kind {
                // Weeks can't be added to days.
                kind = plan.kind
                streak = HabitStreak()
            }
            guard let period = period(containing: day) else {
                // Something extra on a rest day.
                if isDone(day) { streak.add() }
                day += 1
                continue
            }
            if done(in: period.first...period.last) >= period.target {
                streak.add()
            } else if period.last < today, !period.isPartial, !(period.first...period.last).contains(where: isPaused) {
                streak.current = 0
            }
            day = period.last + 1
        }
        return streak
    }

    // MARK: Periods

    private func planIndex(on day: Int) -> Int { plans.lastIndex { $0.from <= day } ?? 0 }

    private func plan(on day: Int) -> HabitPlan { plans[planIndex(on: day)].plan }

    /// Nil on a rest day.
    private func period(containing day: Int) -> Period? {
        let index = planIndex(on: day)
        let (from, plan) = plans[index]
        var period: Period
        switch plan.kind {
        case .weekdays:
            return plan.weekdays.contains((day + 1) % 7) ? Period(first: day, last: day, target: 1) : nil
        case .perWeek:
            let first = day - ((day + 1) % 7 - weekStart + 7) % 7
            period = Period(first: first, last: first + 6, target: min(max(plan.times, 1), 7))
            // Someone who changes the number halfway a week means that week too.
            if let later = plans.last(where: { $0.from <= first + 6 }), later.plan.kind == .perWeek {
                period.target = min(max(later.plan.times, 1), 7)
            }
        case .every:
            period = Self.turn(of: plan, from: from, containing: day)
        }
        // It doesn't reach into days with another kind of plan, or from before the start.
        func isOther(_ other: HabitPlan) -> Bool { plan.kind == .every || other.kind != plan.kind }
        if let next = plans.dropFirst(index + 1).first(where: { isOther($0.plan) }), next.from <= period.last {
            period.last = next.from - 1
            period.isPartial = true
        }
        let previous = plans[..<index].lastIndex { isOther($0.plan) }
        let earliest = max(start, previous.map { plans[$0 + 1].from } ?? start)
        if period.first < earliest {
            period.first = earliest
            period.isPartial = true
        }
        return period.first <= day && day <= period.last ? period : nil
    }

    private static func turn(of plan: HabitPlan, from: Int, containing day: Int) -> Period {
        let interval = max(plan.interval, 1)
        let days = switch plan.unit {
        case .day: interval
        case .week: interval * 7
        case .month, .year: 0
        }
        if days > 0 {
            let first = from + max(day - from, 0) / days * days
            return Period(first: first, last: first + days - 1, target: 1)
        }
        // Counted from the first day each time, so that one on the 31st doesn't stay on the 28th after February.
        let months = plan.unit == .year ? interval * 12 : interval
        let start = DayKey(ordinal: from), key = DayKey(ordinal: day)
        var turns = max((key.year - start.year) * 12 + key.month - start.month, 0) / months
        if turns > 0, start.adding(months: turns * months).ordinal > day { turns -= 1 }
        return Period(
            first: start.adding(months: turns * months).ordinal,
            last: start.adding(months: (turns + 1) * months).ordinal - 1, target: 1
        )
    }
}

private extension HabitStreak {
    mutating func add() {
        current += 1
        best = max(best, current)
    }
}

extension DayKey {
    /// The opposite of `ordinal`.
    init(ordinal: Int) {
        let days = ordinal - 1
        let era = days / 146_097, dayOfEra = days % 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        let month = shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9
        self.init(
            year: era * 400 + yearOfEra + (month <= 2 ? 1 : 0), month: month,
            day: dayOfYear - (153 * shiftedMonth + 2) / 5 + 1
        )
    }
}
