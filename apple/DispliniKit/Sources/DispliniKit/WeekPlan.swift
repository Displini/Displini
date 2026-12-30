import Foundation

/// An ordinary week, made of what happens at the same time every week.
public struct WeekPlan: Sendable {
    public struct Block: Hashable, Identifiable, Sendable {
        public let id: UUID
        public let name: String
        public let start: Int
        /// Before `start` when it ends after midnight.
        public let end: Int
        /// See `DayKey.weekdayIndex`.
        public let weekdays: Set<Int>
        public let breaks: [TimeSpan]

        public init(id: UUID = UUID(), name: String, start: Int, end: Int, weekdays: Set<Int>, breaks: [TimeSpan] = []) {
            self.id = id
            self.name = name
            self.start = start
            self.end = end
            self.weekdays = weekdays
            self.breaks = breaks
        }

        fileprivate var span: Range<Int> { start..<(end > start ? end : end + Timeline.minutesPerDay) }

        /// Without the breaks, in which something else fits.
        fileprivate var busySpans: [Range<Int>] {
            var spans = [span]
            for pause in breaks {
                let shift = pause.start < start ? Timeline.minutesPerDay : 0
                let from = pause.start + shift, until = pause.end + shift
                guard until > from else { continue }
                spans = spans.flatMap { part -> [Range<Int>] in
                    guard from < part.upperBound, until > part.lowerBound else { return [part] }
                    return [part.lowerBound..<max(from, part.lowerBound), min(until, part.upperBound)..<part.upperBound]
                }
            }
            return spans.filter { !$0.isEmpty }
        }
    }

    /// Days that look the same.
    public struct Days: Hashable, Identifiable, Sendable {
        public internal(set) var weekdays: [Int]
        /// In the order they start in.
        public let blocks: [Block]
        /// The minutes someone is awake with nothing planned.
        public let freeMinutes: Int

        public var id: Int { weekdays[0] }
    }

    /// Two things at the same time.
    public struct Clash: Hashable, Identifiable, Sendable {
        public let first: Block
        public let second: Block
        /// The days the first one starts on.
        public let weekdays: [Int]

        public var id: [UUID] { [first.id, second.id] }
    }

    public let days: [Days]
    public let clashes: [Clash]

    /// `awake` gives the times someone gets up and goes to bed on a weekday. Bedtime can be after midnight.
    public init(blocks: [Block], awake: (Int) -> TimeSpan) {
        let blocks = blocks.sorted { ($0.start, $0.name) < ($1.start, $1.name) }
        let day = Timeline.minutesPerDay

        var days: [Days] = []
        for weekday in 0..<7 {
            let times = awake(weekday)
            let window = times.start..<(times.end > times.start ? times.end : times.end + day)
            // A night shift of yesterday, or an early start tomorrow before a late bedtime, takes time too.
            let busy = (-1...1).flatMap { offset in
                blocks.filter { $0.weekdays.contains((weekday + offset + 7) % 7) }
                    .map { ($0.span.lowerBound + offset * day)..<($0.span.upperBound + offset * day) }
            }
            let next = Days(
                weekdays: [weekday],
                blocks: blocks.filter { $0.weekdays.contains(weekday) },
                freeMinutes: window.count - Self.covered(busy, in: window)
            )
            if let same = days.firstIndex(where: { $0.blocks == next.blocks && $0.freeMinutes == next.freeMinutes }) {
                days[same].weekdays.append(weekday)
            } else {
                days.append(next)
            }
        }
        self.days = days

        var clashes: [Clash] = []
        for (index, first) in blocks.enumerated() {
            for second in blocks[(index + 1)...] {
                let weekdays = first.weekdays.sorted().filter { weekday in
                    (-1...1).contains { offset in
                        second.weekdays.contains((weekday + offset + 7) % 7) && first.busySpans.contains { mine in
                            second.busySpans.contains {
                                mine.overlaps(($0.lowerBound + offset * day)..<($0.upperBound + offset * day))
                            }
                        }
                    }
                }
                if !weekdays.isEmpty { clashes.append(Clash(first: first, second: second, weekdays: weekdays)) }
            }
        }
        self.clashes = clashes
    }

    /// The minutes of the window that fall in at least one span.
    private static func covered(_ spans: [Range<Int>], in window: Range<Int>) -> Int {
        var total = 0, reached = window.lowerBound
        for span in spans.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            let from = max(span.lowerBound, reached), until = min(span.upperBound, window.upperBound)
            guard until > from else { continue }
            total += until - from
            reached = until
        }
        return total
    }
}
