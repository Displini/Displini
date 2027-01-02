import Foundation

/// A stretch of a day, in minutes after midnight.
public struct TimeSpan: Codable, Hashable, Sendable {
    public var start: Int
    public var end: Int

    public init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }
}

/// When someone sleeps on certain days, and the routines around it.
public struct SleepPlan: Hashable, Sendable {
    public let wake: Int
    /// Past `Timeline.minutesPerDay` when it is after midnight.
    public let bedtime: Int
    public let windDown: Int

    /// `bedtime` is a time on the clock. One before the wake time falls in the next night.
    public init(wake: Int, bedtime: Int, windDown: Int = 0) {
        self.wake = wake
        self.bedtime = bedtime <= wake ? bedtime + Timeline.minutesPerDay : bedtime
        self.windDown = windDown
    }

    public var windDownStart: Int { bedtime - windDown }
    public var minutesAsleep: Int { wake + Timeline.minutesPerDay - bedtime }
}

public enum Nudges {
    /// Every `interval` minutes after `start`, up to `end`, but not during breaks.
    public static func times(from start: Int, until end: Int, every interval: Int, breaks: [TimeSpan] = []) -> [Int] {
        guard interval > 0 else { return [] }
        return stride(from: start + interval, to: end, by: interval).filter { minute in
            minute < Timeline.minutesPerDay && !breaks.contains { minute >= $0.start && minute < $0.end }
        }
    }
}

public enum PayFrequency: String, CaseIterable, Sendable {
    case monthly, weekly, biweekly, triweekly

    /// `first` is any earlier payday. It sets the day of the month or the day of the week.
    public func isPayday(_ day: DayKey, first: DayKey) -> Bool {
        guard day >= first else { return false }
        let weeks: Int
        switch self {
        case .monthly: return day.day == min(first.day, DayKey.daysIn(month: day.month, year: day.year))
        case .weekly: weeks = 1
        case .biweekly: weeks = 2
        case .triweekly: weeks = 3
        }
        return (day.ordinal - first.ordinal) % (7 * weeks) == 0
    }
}

public enum WaterUnit: String, CaseIterable, Codable, Sendable {
    case ml, oz

    private static let mlPerOunce = 29.5735

    public func amount(fromMl ml: Int) -> Int {
        self == .ml ? ml : Int((Double(ml) / Self.mlPerOunce).rounded())
    }

    public func ml(from amount: Int) -> Int {
        self == .ml ? amount : Int((Double(amount) * Self.mlPerOunce).rounded())
    }

    public var quickAmounts: [Int] {
        self == .ml ? [250, 500, 750, 1000] : [8, 16, 24, 32]
    }
}
