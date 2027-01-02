import Foundation

/// A task in one line, such as "Dentist tomorrow at 3pm", read without asking anything back.
///
/// Siri saves it right away, so what isn't clear stays in the title instead of becoming a wrong day.
public struct SpokenTask: Hashable, Sendable {
    public let title: String
    /// Empty for a reminder. More than one for "Tuesday and Thursday".
    public private(set) var days: [DayKey] = []
    /// Minutes after midnight, or nil for all day.
    public private(set) var start: Int?
    public let duration: Int
    public private(set) var repeats: RepeatRule?
    /// The days of the week for something that repeats on several, see `PlannerTask.repeatWeekdays`.
    public private(set) var weekdays: [Int] = []

    /// Nil when there is nothing to add.
    public init?(_ text: String, now: WallTime, defaultDuration: Int) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let spoken = SpokenTime(text, today: now.day)
        duration = spoken.duration ?? defaultDuration

        let isUnclear = spoken.isAfterPayday || spoken.shift != nil || spoken.dayShift != nil || spoken.perWeek != nil || spoken.wantsOther
        guard !isUnclear else {
            title = Self.title(text, orElse: text)
            return
        }
        title = Self.title(spoken.rest, orElse: text)
        repeats = spoken.repeats
        start = spoken.times.first ?? spoken.latest.map { max($0 - duration, 0) }

        var named = spoken.days.map { max($0, now.day) }
        if !spoken.listsDays { named = Array(named.prefix(1)) }
        if named.isEmpty, let deadline = spoken.deadline { named = [deadline] }
        // "At 8" in the afternoon is about the evening.
        if let time = start, spoken.isVague, named.first ?? now.day == now.day, time <= now.minute, time + 12 * 60 > now.minute {
            start = time + 12 * 60
        }
        if named.isEmpty, repeats != nil || spoken.isSoon { named = [now.day] }
        if named.isEmpty, let start { named = [start > now.minute ? now.day : now.day.adding(days: 1)] }
        // "Tomorrow evening". Without a day, "evening" can be part of the name, as in "evening dress".
        if start == nil, let part = spoken.part, let day = named.first {
            if day > now.day || repeats != nil || now.minute < part.start {
                start = part.start
            } else if now.minute < part.end {
                start = min((now.minute / 15 + 1) * 15, part.end - 15)
            }
        }
        if let rule = repeats, rule.picksWeekdays, named.count > 1 {
            weekdays = Set(named.map(\.weekdayIndex)).sorted()
            named = [named.min() ?? now.day]
        }
        days = Set(named).sorted()
    }

    /// Takes away "remind me to", which people say to Siri out of habit.
    private static func title(_ words: String, orElse text: String) -> String {
        let opening = #"^(?:please\s+)?(?:remind me(?:\s+to|\s+about)?|(?:add|create|make)(?:\s+(?:a|an))?(?:\s+new)?\s+(?:task|reminder)(?:\s+(?:to|for|called))?|i\s+(?:need|have|want)\s+to|herinner me(?:\s+eraan)?(?:\s+om)?)\s+"#
        let short = words.replacingOccurrences(of: opening, with: "", options: [.regularExpression, .caseInsensitive])
        let title = short.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = title.isEmpty ? text : title
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}

/// What Siri says. Everything is one short sentence, because nobody can look back at it.
public struct SpokenReply {
    /// Someone can't remember more than this from listening.
    private static let most = 5

    private let now: WallTime
    private let clock: (Int) -> String
    private var words: ReadyAnswers { ReadyAnswers(now: now, isDutch: false, clock: clock) }

    /// `clock` writes a time in the person's own 12 or 24 hour style.
    public init(now: WallTime, clock: @escaping (Int) -> String) {
        self.now = now
        self.clock = clock
    }

    public func added(_ task: SpokenTask) -> String {
        guard let first = task.days.first else { return "Added \(task.title) to your reminders." }
        let time = task.start.map { " at \(clock($0))" } ?? ""
        if let rule = task.repeats {
            let when = switch rule {
            case .daily: "every day"
            case .weekdays: "every weekday"
            case .weekly: "every week"
            case .biweekly: "every two weeks"
            case .monthly: "every month"
            case .yearly: "every year"
            // Never heard in a sentence, see `SpokenTime.repeats`.
            case .afterDone: "again after it is done"
            }
            return "Added \(task.title) \(when)\(time), starting \(name(first))."
        }
        return "Added \(task.title) for \(list(task.days.map(name)))\(time)."
    }

    /// What is still to come on a day.
    public func agenda(of day: PlannerSnapshot.Day) -> String {
        let left = day.entries.filter { entry in
            guard !entry.isDone else { return false }
            // A task stays until it is done. An appointment is over when its time is.
            return entry.taskID != nil || day.day > now.day || (entry.span.map { $0.end > now.minute } ?? true)
        }
        let isToday = day.day == now.day
        guard !left.isEmpty else {
            return isToday && !day.entries.isEmpty ? "Nothing is left for today." : "Nothing is planned for \(name(day.day))."
        }
        let things = left.map { entry in entry.title + (entry.start.map { " at \(clock($0))" } ?? "") }
        return "You have \(count(left.count, "thing"))\(isToday ? " left" : "") \(name(day.day)): \(shortened(things))."
    }

    public func reminders(_ entries: [PlannerSnapshot.Entry]) -> String {
        guard !entries.isEmpty else { return "You have no open reminders." }
        // Important ones first, otherwise in the order they came in.
        let titles = (entries.filter(\.isImportant) + entries.filter { !$0.isImportant }).map(\.title)
        return "You have \(count(entries.count, "reminder")): \(shortened(titles))."
    }

    private func name(_ day: DayKey) -> String { words.inSentence(words.name(day)) }

    private func count(_ number: Int, _ thing: String) -> String { "\(number) \(thing)\(number == 1 ? "" : "s")" }

    private func shortened(_ things: [String]) -> String {
        // "And 1 more" takes as long to say as the thing itself.
        guard things.count > Self.most + 1 else { return list(things) }
        return list(things.prefix(Self.most) + ["\(things.count - Self.most) more"])
    }

    private func list(_ things: [String]) -> String {
        guard let last = things.last, things.count > 1 else { return things.first ?? "" }
        return things.dropLast().joined(separator: ", ") + " and " + last
    }
}
