import Foundation

/// Where the weeks of the month page stand. They go on and on, below each other, all equally high, and the open day
/// has its panel below its week.
public struct WeekScroll: Equatable, Sendable {
    /// How many weeks there are before and after the one with the anchor: 20 years.
    public static let reach = 1040
    public static let count = reach * 2 + 1

    private let anchor: DayKey
    public var weekHeight: Double
    public var openWeek: Int?
    public var panelHeight = 0.0

    public init(anchor: DayKey, weekHeight: Double, calendar: Calendar = .current) {
        self.anchor = anchor.week(calendar: calendar)[0]
        self.weekHeight = max(1, weekHeight)
    }

    public var totalHeight: Double { Double(Self.count) * weekHeight + (openWeek == nil ? 0 : panelHeight) }

    public func days(of week: Int) -> [DayKey] {
        let first = anchor.adding(days: (week - Self.reach) * 7)
        return (0..<7).map { first.adding(days: $0) }
    }

    public func week(of day: DayKey) -> Int {
        let week = Int((Double(day.ordinal - anchor.ordinal) / 7).rounded(.down)) + Self.reach
        return min(max(week, 0), Self.count - 1)
    }

    public func top(of week: Int) -> Double {
        let isBelowPanel = openWeek.map { week > $0 } ?? false
        return Double(week) * weekHeight + (isBelowPanel ? panelHeight : 0)
    }

    public func week(at y: Double) -> Int {
        var y = y
        if let openWeek {
            let panelTop = Double(openWeek + 1) * weekHeight
            // Everything in the panel belongs to the week above it.
            if y >= panelTop { y = y < panelTop + panelHeight ? panelTop - 1 : y - panelHeight }
        }
        return min(max(Int((y / weekHeight).rounded(.down)), 0), Self.count - 1)
    }

    /// The month that the page is about: the one in which its first week ends. Half a week further, it is the next one.
    public func month(at y: Double) -> DayKey {
        let last = days(of: week(at: y + weekHeight / 2))[6]
        return DayKey(year: last.year, month: last.month, day: 1)
    }

    /// The first week on the page for a day: the start of its month, unless the day itself would then be out of sight.
    public func start(for day: DayKey, rows: Int) -> Int {
        let first = week(of: DayKey(year: day.year, month: day.month, day: 1))
        return max(first, week(of: day) - max(1, rows) + 1)
    }

    /// The place closest to `y` where the open week and its panel are both in sight.
    public func revealing(from y: Double, viewport: Double) -> Double {
        guard let openWeek else { return y }
        let top = Double(openWeek) * weekHeight
        return min(top, max(y, top + weekHeight + panelHeight - viewport))
    }
}
