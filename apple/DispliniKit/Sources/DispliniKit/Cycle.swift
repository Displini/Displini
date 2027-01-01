import Foundation

/// How much blood there was. The names are stored, so they must stay the same.
public enum CycleFlow: String, CaseIterable, Sendable {
    /// A little blood outside a period.
    case spotting
    case light, medium, heavy

    public var strength: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

public enum SymptomLevel: Int, CaseIterable, Sendable {
    case mild = 1, moderate, severe
}

/// What decides whether an estimate makes sense.
public enum CycleSituation: String, CaseIterable, Sendable {
    case natural, hormonal, pregnant, breastfeeding, perimenopause

    /// Without periods, or while they come back after a birth, earlier cycles say nothing about the next one.
    public var hasEstimates: Bool { self != .pregnant && self != .breastfeeding }

    /// Some contraception stops ovulation, and in perimenopause it can't be told from earlier cycles.
    public var canOvulate: Bool { self == .natural }
}

/// What was logged on one day, without the database.
public struct CycleLog: Sendable {
    public var day: DayKey
    public var flow: CycleFlow?
    /// With how bad each one was, if someone said so.
    public var symptoms: [String: SymptomLevel?]

    public init(day: DayKey, flow: CycleFlow? = nil, symptoms: [String: SymptomLevel?] = [:]) {
        self.day = day
        self.flow = flow
        self.symptoms = symptoms
    }

    public var isPeriod: Bool { flow.map { $0 != .spotting } ?? false }
}

/// An estimate of the next periods, from the days that were logged.
public struct CycleForecast: Hashable, Sendable {
    public struct Period: Hashable, Sendable {
        public let start: DayKey
        /// In days.
        public let length: Int

        public var end: DayKey { start.adding(days: length - 1) }
    }

    public static let defaultCycle = 28
    public static let defaultPeriod = 5
    /// What the NHS calls typical, for someone with no cycles of their own yet.
    public static let typicalCycle = 21...35
    /// Blood this soon after a start belongs to the same period, also when the days between weren't logged.
    private static let samePeriod = 10
    /// A period can't start sooner than this after the one before.
    public static let shortestCycle = 15
    /// Something longer is more likely a pause, such as a pregnancy.
    private static let longestCycle = 120

    /// Oldest first.
    public let periods: [Period]
    /// The lengths of the last cycles that the estimate uses, at most six. Oldest first.
    public let recentCycles: [Int]
    public let cycleLength: Int
    public let periodLength: Int
    /// How long the cycle is at least and at most, to go by the last ones.
    public let cycleRange: ClosedRange<Int>

    public init(periodDays: [DayKey]) {
        periods = Self.periods(from: periodDays)
        let cycles = zip(periods, periods.dropFirst())
            .map { $1.start.ordinal - $0.start.ordinal }
            .filter { $0 <= Self.longestCycle }
            .suffix(6)
        recentCycles = Self.withoutMissedPeriods(Array(cycles))
        cycleLength = Self.average(recentCycles) ?? Self.defaultCycle
        // Of a period of one day, most likely only the start was logged. The newest one may still be going on.
        periodLength = Self.average(periods.dropLast().suffix(6).map(\.length).filter { $0 > 1 }) ?? Self.defaultPeriod

        if let shortest = recentCycles.min(), let longest = recentCycles.max() {
            // One person's cycles differ by 2 to 3 days on average, and one cycle says little.
            let margin = recentCycles.count == 1 ? 4 : 2
            cycleRange = min(shortest, cycleLength - margin)...max(longest, cycleLength + margin)
        } else {
            cycleRange = Self.typicalCycle
        }
    }

    private static func periods(from days: [DayKey]) -> [Period] {
        // First the days in a row, where one day without an entry doesn't matter.
        var runs: [(start: DayKey, end: DayKey)] = []
        for day in Set(days).sorted() {
            if let last = runs.last, day.ordinal - last.end.ordinal <= 2 {
                runs[runs.count - 1].end = day
            } else {
                runs.append((day, day))
            }
        }
        var periods: [Period] = []
        for run in runs {
            let distance = periods.last.map { run.start.ordinal - $0.start.ordinal }
            if let distance, let last = periods.last, distance < samePeriod {
                periods[periods.count - 1] = Period(start: last.start, length: run.end.ordinal - last.start.ordinal + 1)
            } else if distance.map({ $0 >= shortestCycle }) ?? true {
                periods.append(Period(start: run.start, length: run.end.ordinal - run.start.ordinal + 1))
            }
            // Anything between is blood between two periods, which doesn't change when the next one comes.
        }
        return periods
    }

    /// A cycle of about twice the usual length is more likely a period that nobody logged.
    private static func withoutMissedPeriods(_ cycles: [Int]) -> [Int] {
        guard cycles.count >= 3 else { return cycles }
        let usual = cycles.sorted()[(cycles.count - 1) / 2]
        return cycles.filter { Double($0) < Double(usual) * 1.8 }
    }

    /// Whether the estimate comes from someone's own cycles, and not from what is typical.
    public var usesOwnCycles: Bool { !recentCycles.isEmpty }

    public var nextStart: DayKey? { periods.last?.start.adding(days: cycleLength) }

    /// The days on which the next period most likely starts.
    public var nextStartRange: ClosedRange<DayKey>? {
        periods.last.map { $0.start.adding(days: cycleRange.lowerBound)...$0.start.adding(days: cycleRange.upperBound) }
    }

    /// Usually 10 to 16 days before the next period. This is about the middle.
    public var nextOvulation: DayKey? { nextStart?.adding(days: -14) }

    /// Days past the expected one, once it is later than the last cycles explain.
    public func daysLate(on today: DayKey) -> Int? {
        guard let nextStart, let latest = nextStartRange?.upperBound, today > latest else { return nil }
        return today.ordinal - nextStart.ordinal
    }

    /// Looks `cycles` periods ahead. While a period is a little late it is expected from today on,
    /// and when it is much later nothing can be said.
    public func predictsPeriod(on day: DayKey, today: DayKey, cycles: Int = 3) -> Bool {
        guard let nextStart, daysLate(on: today) == nil else { return false }
        let distance = day.ordinal - max(nextStart, today).ordinal
        return distance >= 0 && distance < cycleLength * cycles && distance % cycleLength < periodLength
    }

    /// The number of the cycle's day, where 1 is the first day of the period.
    public func cycleDay(on day: DayKey) -> Int? {
        periods.last { $0.start <= day }.map { day.ordinal - $0.start.ordinal + 1 }
    }

    /// A period with only its first day logged, which can still be filled in.
    public func openPeriod(on today: DayKey) -> Period? {
        guard let last = periods.last, last.length == 1, last.start < today,
              today.ordinal - last.start.ordinal < Self.shortestCycle else { return nil }
        return last
    }

    /// Whether blood on this day would start a new period.
    public func canStart(on day: DayKey) -> Bool {
        periods.allSatisfy { abs($0.start.ordinal - day.ordinal) >= Self.shortestCycle }
    }

    private static func average(_ values: some Collection<Int>) -> Int? {
        values.isEmpty ? nil : Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
    }
}

/// When in the cycle a symptom usually comes. Only tells what was logged, never why.
public struct CyclePattern: Hashable, Sendable {
    public enum Moment: Hashable, Sendable {
        /// Counted back from the next period, where 1 is the day before it.
        case before(ClosedRange<Int>)
        /// Days of the cycle.
        case days(ClosedRange<Int>)
    }

    public let symptom: String
    public let moment: Moment
    /// In how many of the finished cycles it came at that moment.
    public let cycles: Int
    public let of: Int

    /// The fewest finished cycles that say anything. Doctors also ask for a diary of two.
    public static let fewestCycles = 2
    /// Symptoms of PMS start in the two weeks before a period.
    private static let daysBefore = 14
    private static let mostCycles = 6

    private enum Part: Hashable { case period, middle, before }

    /// The most common first.
    public static func find(in logs: [CycleLog]) -> [CyclePattern] {
        let periods = CycleForecast(periodDays: logs.filter(\.isPeriod).map(\.day)).periods
        // A very long one is a pause or a period that wasn't logged.
        let cycles = zip(periods, periods.dropFirst())
            .filter { $1.start.ordinal - $0.start.ordinal <= 60 }
            .suffix(mostCycles)
        guard cycles.count >= fewestCycles else { return [] }

        // For each symptom and part of the cycle: the first and last day of it in each cycle.
        var found: [String: [Part: [(first: Int, last: Int)]]] = [:]
        for (period, next) in cycles {
            var days: [String: [Part: [Int]]] = [:]
            for log in logs where log.day >= period.start && log.day < next.start {
                let number = log.day.ordinal - period.start.ordinal + 1
                let left = next.start.ordinal - log.day.ordinal
                let part: Part = log.isPeriod || number <= period.length ? .period : left <= daysBefore ? .before : .middle
                for symptom in log.symptoms.keys {
                    days[symptom, default: [:]][part, default: []].append(part == .before ? left : number)
                }
            }
            for (symptom, parts) in days {
                for (part, numbers) in parts {
                    guard let first = numbers.min(), let last = numbers.max() else { continue }
                    found[symptom, default: [:]][part, default: []].append((first, last))
                }
            }
        }
        return found.flatMap { symptom, parts in
            parts.compactMap { part, spans -> CyclePattern? in
                guard spans.count >= fewestCycles, spans.count * 2 >= cycles.count else { return nil }
                let first = middle(spans.map(\.first)), last = middle(spans.map(\.last))
                let range = min(first, last)...max(first, last)
                return CyclePattern(
                    symptom: symptom, moment: part == .before ? .before(range) : .days(range),
                    cycles: spans.count, of: cycles.count
                )
            }
        }
        .sorted { ($1.cycles, $0.symptom, $0.order) < ($0.cycles, $1.symptom, $1.order) }
    }

    private var order: Int {
        switch moment {
        case .days(let range): range.lowerBound
        case .before(let range): 1000 - range.lowerBound
        }
    }

    private static func middle(_ values: [Int]) -> Int { values.sorted()[values.count / 2] }
}

/// The last cycles in numbers, to take to a doctor.
public struct CycleSummary: Sendable {
    public struct Row: Hashable, Sendable {
        public let start: DayKey
        /// In days. Nil for a period of which only the start was logged.
        public let length: Int?
        /// Days until the next period. Nil for the newest.
        public let cycle: Int?
        public let heaviest: CycleFlow
        public let heavyDays: Int
        /// Days with spotting until the next period.
        public let spottingDays: Int
    }

    public struct Symptom: Hashable, Sendable {
        public let id: String
        public let days: Int
        public let worst: SymptomLevel?
        public let severeDays: Int
    }

    /// The newest first.
    public let rows: [Row]
    /// The most common first.
    public let symptoms: [Symptom]
    public let from: DayKey
    public let until: DayKey

    public init(logs: [CycleLog], today: DayKey) {
        let first = today.adding(months: -12)
        let recent = logs.filter { $0.day >= first && $0.day <= today }
        from = recent.map(\.day).min() ?? today
        until = today
        // All logs, so that a period that began before the first day keeps its start.
        let periods = CycleForecast(periodDays: logs.filter(\.isPeriod).map(\.day)).periods
        rows = periods.enumerated().filter { $1.start >= first && $1.start <= today }.map { index, period in
            let next = index + 1 < periods.count ? periods[index + 1].start : nil
            let days = logs.filter { log in log.day >= period.start && next.map { log.day < $0 } ?? true }
            return Row(
                start: period.start, length: period.length > 1 ? period.length : nil,
                cycle: next.map { $0.ordinal - period.start.ordinal },
                heaviest: days.filter(\.isPeriod).compactMap(\.flow).max { $0.strength < $1.strength } ?? .medium,
                heavyDays: days.count { $0.flow == .heavy }, spottingDays: days.count { $0.flow == .spotting }
            )
        }
        .reversed()

        var levels: [String: [SymptomLevel?]] = [:]
        for log in recent {
            for (symptom, level) in log.symptoms { levels[symptom, default: []].append(level) }
        }
        symptoms = levels.map { id, levels in
            let known = levels.compactMap { $0 }
            return Symptom(
                id: id, days: levels.count, worst: known.max { $0.rawValue < $1.rawValue },
                severeDays: known.count { $0 == .severe }
            )
        }
        .sorted { ($1.days, $0.id) < ($0.days, $1.id) }
    }
}

/// One entry about blood in Apple Health, which can last several days.
public struct CycleHealthSample: Sendable {
    public var first: DayKey
    public var last: DayKey
    /// Nil when the entry says that there was no blood.
    public var flow: CycleFlow?

    public init(first: DayKey, last: DayKey, flow: CycleFlow?) {
        self.first = first
        self.last = last
        self.flow = flow
    }

    /// The most blood of each day.
    public static func days(from samples: [CycleHealthSample]) -> [DayKey: CycleFlow] {
        var days: [DayKey: CycleFlow] = [:]
        for sample in samples {
            guard let flow = sample.flow, sample.last >= sample.first else { continue }
            // Another app wrote this, so it can be anything.
            for offset in 0...min(sample.last.ordinal - sample.first.ordinal, 30) {
                let day = sample.first.adding(days: offset)
                if let known = days[day], known.strength >= flow.strength { continue }
                days[day] = flow
            }
        }
        return days
    }
}
