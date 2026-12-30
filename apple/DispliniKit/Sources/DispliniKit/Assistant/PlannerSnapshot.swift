import Foundation

/// What the assistant knows about the planner when it answers a question.
public struct PlannerSnapshot: Sendable {
    public struct Entry: Hashable, Sendable {
        public enum Source: Hashable, Sendable {
            case task(UUID)
            /// From a connected calendar, which Displini can't change.
            case event
            case tracker
        }

        public let source: Source
        public let title: String
        public let emoji: String
        /// Nil for a reminder without a day.
        public let day: DayKey?
        /// Minutes after midnight, or nil for all day.
        public let start: Int?
        public let duration: Int
        public let isDone: Bool
        public let isImportant: Bool
        public let repeats: Bool

        public init(
            source: Source, title: String, emoji: String = "📝", day: DayKey?, start: Int?, duration: Int,
            isDone: Bool = false, isImportant: Bool = false, repeats: Bool = false
        ) {
            self.source = source
            self.title = title
            self.emoji = emoji
            self.day = day
            self.start = start
            self.duration = duration
            self.isDone = isDone
            self.isImportant = isImportant
            self.repeats = repeats
        }

        public var taskID: UUID? {
            if case .task(let id) = source { id } else { nil }
        }

        var span: TimeSpan? {
            start.map { TimeSpan(start: $0, end: min($0 + max(duration, 1), Timeline.minutesPerDay)) }
        }
    }

    public struct Day: Sendable {
        public let day: DayKey
        public let wake: Int
        /// Past `Timeline.minutesPerDay` when it is after midnight.
        public let bedtime: Int
        public let entries: [Entry]

        public init(day: DayKey, wake: Int, bedtime: Int, entries: [Entry]) {
            self.day = day
            self.wake = wake
            self.bedtime = bedtime
            self.entries = entries.sorted { ($0.start ?? -1) < ($1.start ?? -1) }
        }

        /// How long everything on this day takes together.
        public var plannedMinutes: Int { entries.compactMap(\.span).reduce(0) { $0 + $1.end - $1.start } }

        /// Only what is in one part of the day, or lasts all day.
        func only(_ part: TimeSpan) -> Day {
            Day(day: day, wake: max(wake, part.start), bedtime: min(bedtime, part.end), entries: entries.filter { entry in
                entry.span.map { $0.start < part.end && part.start < $0.end } ?? true
            })
        }

        /// The free time between waking up and going to bed, after `now` when this day is today.
        public func freeTime(now: WallTime, adding taken: [TimeSpan] = [], minimum: Int = 15) -> [TimeSpan] {
            guard day >= now.day else { return [] }
            var from = wake
            if day == now.day { from = max(from, (now.minute / 15 + 1) * 15) }
            let end = min(bedtime, Timeline.minutesPerDay)
            var free: [TimeSpan] = []
            for busy in (entries.compactMap(\.span) + taken).sorted(by: { $0.start < $1.start }) {
                let until = min(busy.start, end)
                if until - from >= minimum { free.append(TimeSpan(start: from, end: until)) }
                from = max(from, busy.end)
            }
            if end - from >= minimum { free.append(TimeSpan(start: from, end: end)) }
            return free
        }
    }

    public let now: WallTime
    /// The day on screen.
    public let selected: DayKey
    public let days: [Day]
    public let reminders: [Entry]
    /// Unfinished tasks from earlier days.
    public let missed: [Entry]
    /// Things on other days that share a word with the question.
    public let found: [Entry]
    /// Short lines about the trackers.
    public let facts: [String]
    /// The next one, when it is known.
    public var payday: DayKey?

    public init(
        now: WallTime, selected: DayKey, days: [Day], reminders: [Entry] = [], missed: [Entry] = [],
        found: [Entry] = [], facts: [String] = [], payday: DayKey? = nil
    ) {
        self.now = now
        self.selected = selected
        self.days = days.sorted { $0.day < $1.day }
        self.reminders = reminders
        self.missed = missed
        self.found = found
        self.facts = facts
        self.payday = payday
    }

    // MARK: For the model

    /// `isShort` is for when the full text did not fit.
    /// With `only`, the coming week is left out except for those days.
    public func text(isShort: Bool = false, only wanted: [DayKey] = [], showsFreeTime: Bool = true) -> String {
        let perDay = isShort ? 6 : 12
        var lines = ["Now: \(Self.name(now.day)), \(Self.clock(now.minute))."]
        if selected != now.day { lines.append("The person is looking at \(Self.name(selected)).") }

        for day in days where wanted.isEmpty || wanted.contains(day.day) {
            // Past the coming days, only a day that has something is worth its room.
            if isShort, day.day != now.day, day.day != selected, day.entries.isEmpty { continue }
            let label = day.day == now.day ? ", today" : day.day == now.day.adding(days: 1) ? ", tomorrow" : ""
            lines.append("\n\(Self.name(day.day))\(label):")
            lines += day.entries.prefix(perDay).map { "- \(Self.describe($0))" }
            if day.entries.isEmpty { lines.append("- nothing planned") }
            if day.entries.count > perDay { lines.append("- and \(day.entries.count - perDay) more") }
            let free = day.freeTime(now: now, minimum: 30)
            if showsFreeTime, day.day >= now.day {
                lines.append("Free: " + (free.isEmpty ? "none" : free.map { "\(Self.clock($0.start))-\(Self.clock($0.end))" }
                    .joined(separator: ", ")))
            }
        }
        func list(_ title: String, _ entries: [Entry], withDay: Bool) {
            guard !entries.isEmpty else { return }
            lines.append("\n\(title):")
            lines += entries.prefix(isShort ? 5 : 10).map { entry in
                "- \(withDay ? entry.day.map { "\(Self.name($0)), " } ?? "" : "")\(Self.describe(entry, showsAllDay: withDay))"
            }
        }
        if wanted.isEmpty {
            list("Reminders without a day", reminders, withDay: false)
            list("Not finished on earlier days", missed, withDay: true)
        }
        list("Also in the planner", found, withDay: true)
        if !facts.isEmpty, wanted.isEmpty || wanted.contains(now.day) { lines += ["\nTrackers:"] + facts.map { "- \($0)" } }
        return lines.joined(separator: "\n")
    }

    private static func describe(_ entry: Entry, showsAllDay: Bool = true) -> String {
        // One entry must stay one line, and can't be long enough to push out the rest.
        var text = String(entry.title.split(whereSeparator: \.isNewline).joined(separator: " ").prefix(60))
        text += entry.span.map { ", from \(clock($0.start)) to \(clock($0.end))" } ?? (showsAllDay ? ", all day" : "")
        if entry.isImportant { text += " (important)" }
        if entry.repeats { text += " (repeats)" }
        if entry.source == .event { text += " (calendar event)" }
        if entry.isDone { text += " (done)" }
        return text
    }

    /// Written out, because the model copies what it reads into its answer.
    private static func name(_ day: DayKey) -> String {
        let weekday = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][day.weekdayIndex]
        let month = [
            "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
            "November", "December",
        ][day.month - 1]
        return "\(weekday) \(day.day) \(month)"
    }

    /// Always 24-hour, so the model reads one format.
    static func clock(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}
