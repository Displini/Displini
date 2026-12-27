import Foundation

/// A change to the planner that a language model asked for, before it is checked.
public struct AssistantRequest: Hashable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case addTask, addReminder, moveTask, finishTask, deleteTask, logWater
    }

    public var kind: Kind
    public var title: String
    public var emoji: String
    /// `DayKey.string`
    public var day: String
    /// 24-hour, such as 14:30.
    public var time: String
    public var minutes: Int
    public var steps: [String]
    public var repeats: RepeatRule?
    public var milliliters: Int

    public init(
        kind: Kind, title: String = "", emoji: String = "", day: String = "", time: String = "", minutes: Int = 0,
        steps: [String] = [], repeats: RepeatRule? = nil, milliliters: Int = 0
    ) {
        self.kind = kind
        self.title = title
        self.emoji = emoji
        self.day = day
        self.time = time
        self.minutes = minutes
        self.steps = steps
        self.repeats = repeats
        self.milliliters = milliliters
    }
}

/// A change the person can accept. Nothing happens until they do.
public struct AssistantProposal: Identifiable, Hashable, Sendable {
    public enum Change: Hashable, Sendable {
        case add(steps: [String], repeats: RepeatRule?)
        /// Gives a reminder a day.
        case schedule(UUID)
        case move(UUID, from: DayKey)
        case finish(UUID)
        case delete(UUID)
        case water(ml: Int)
    }

    public let id: UUID
    public let change: Change
    public let title: String
    public let emoji: String
    /// Nil for a reminder.
    public let day: DayKey?
    /// Minutes after midnight, or nil for all day.
    public let start: Int?
    public let duration: Int
    /// Something else at the same time.
    public let overlaps: String?

    public init(
        change: Change, title: String, emoji: String, day: DayKey?, start: Int?, duration: Int, overlaps: String? = nil
    ) {
        id = UUID()
        self.change = change
        self.title = title
        self.emoji = emoji
        self.day = day
        self.start = start
        self.duration = duration
        self.overlaps = overlaps
    }
}

/// Turns requests into proposals that fit the planner.
public struct ProposalMaker {
    /// Why a request became nothing.
    public enum Problem: Hashable, Sendable {
        case notFound(String)
        case isEvent(String)
        case alreadyPlanned(String)
    }

    public let snapshot: PlannerSnapshot
    /// Reads a day that the snapshot may not have.
    let load: (DayKey) -> PlannerSnapshot.Day
    public private(set) var proposals: [AssistantProposal] = []
    public private(set) var problems: [Problem] = []

    public init(snapshot: PlannerSnapshot, load: @escaping (DayKey) -> PlannerSnapshot.Day) {
        self.snapshot = snapshot
        self.load = load
    }

    // MARK: From a model

    public mutating func add(_ requests: [AssistantRequest], question: String, defaultDuration: Int) {
        let spoken = SpokenTime(question, today: snapshot.now.day)
        let adds = requests.filter { $0.kind == .addTask }.count
        for var request in requests.prefix(8) {
            // A model can get the day or time wrong that the person typed. With one of each there is no doubt.
            if request.kind == .addTask {
                if spoken.days.count == 1 { request.day = spoken.days[0].string }
                if spoken.times.count == 1, adds == 1 { request.time = PlannerSnapshot.clock(spoken.times[0]) }
                if let duration = spoken.duration, adds == 1 { request.minutes = duration }
            }
            add(request, spoken: spoken, defaultDuration: defaultDuration)
        }
    }

    private mutating func add(_ request: AssistantRequest, spoken: SpokenTime, defaultDuration: Int) {
        let title = request.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let day = DayKey(request.day)
        let time = Self.minute(request.time)
        guard request.kind == .logWater || !title.isEmpty else { return }

        switch request.kind {
        case .logWater:
            guard (1...5000).contains(request.milliliters) else { return }
            propose(.water(ml: request.milliliters), title: "", emoji: "💧", day: snapshot.now.day, start: nil, duration: 0)

        case .addReminder:
            guard !snapshot.reminders.contains(where: { Self.isSame($0.title, title) }) else {
                return problems.append(.alreadyPlanned(title))
            }
            propose(.add(steps: Self.clean(request.steps), repeats: nil), title: title, emoji: request.emoji,
                    day: nil, start: nil, duration: defaultDuration)

        case .addTask:
            let target = max(day ?? snapshot.selected, snapshot.now.day)
            let reminder = snapshot.reminders.first { Self.isSame($0.title, title) }
            let isPlanned = load(target).entries.contains { Self.isSame($0.title, title) && !$0.isDone }
                || proposals.contains { $0.day == target && Self.isSame($0.title, title) }
            guard !isPlanned || time.map(spoken.mentions) == true else { return problems.append(.alreadyPlanned(title)) }
            var duration = request.minutes > 0 ? min(max(request.minutes, 5), 12 * 60) : defaultDuration
            if let reminder, spoken.duration == nil { duration = reminder.duration }
            let start = place(on: target, wanted: time, duration: duration, isFixed: time.map(spoken.mentions) ?? false)
            if let id = reminder?.taskID, request.repeats == nil {
                propose(.schedule(id), title: reminder!.title, emoji: reminder!.emoji, day: target, start: start, duration: duration)
            } else {
                propose(.add(steps: Self.clean(request.steps), repeats: request.repeats), title: title,
                        emoji: request.emoji, day: target, start: start, duration: duration)
            }

        case .moveTask, .finishTask, .deleteTask:
            change(request.kind, title: title, day: day, time: time, spoken: spoken)
        }
    }

    private mutating func change(_ kind: AssistantRequest.Kind, title: String, day: DayKey?, time: Int?, spoken: SpokenTime) {
        guard let entry = find(title, near: kind == .moveTask ? spoken.days : spoken.days + [day].compactMap { $0 },
                               skipsDone: kind != .deleteTask) else {
            return problems.append(isEvent(title) ? .isEvent(title) : .notFound(title))
        }
        guard let id = entry.taskID, !proposals.contains(where: { $0.taskID == id && $0.day == entry.day }) else { return }
        switch kind {
        case .finishTask:
            propose(.finish(id), title: entry.title, emoji: entry.emoji, day: entry.day, start: entry.start, duration: entry.duration)
        case .deleteTask:
            propose(.delete(id), title: entry.title, emoji: entry.emoji, day: entry.day, start: entry.start, duration: entry.duration)
        default:
            let target = max(day ?? entry.day ?? snapshot.selected, snapshot.now.day)
            // Only another day: the task keeps its time, or stays all day.
            var start = entry.start
            if let time {
                start = place(on: target, wanted: time, duration: entry.duration,
                              isFixed: spoken.mentions(time: time) || time == entry.start, ignoring: id)
            } else if entry.day == nil || (target == snapshot.now.day && (start ?? .max) <= snapshot.now.minute) {
                start = place(on: target, wanted: nil, duration: entry.duration, isFixed: false, ignoring: id)
            }
            guard target != entry.day || start != entry.start else { return }
            propose(entry.day.map { .move(id, from: $0) } ?? .schedule(id), title: entry.title, emoji: entry.emoji,
                    day: target, start: start, duration: entry.duration)
        }
    }

    // MARK: Without a model

    /// Puts existing reminders or missed tasks into a day's free time. Leaves out what doesn't fit.
    public mutating func plan(_ entries: [PlannerSnapshot.Entry], on day: DayKey, limit: Int) {
        for entry in entries.filter(\.isImportant) + entries.filter({ !$0.isImportant }) {
            guard proposals.count < limit, let id = entry.taskID else { continue }
            let change = entry.day.map { AssistantProposal.Change.move(id, from: $0) } ?? .schedule(id)
            var start: Int?
            if entry.day == nil || entry.start != nil {
                start = freeStart(on: day, from: 0, duration: entry.duration)
                if start == nil { continue }
            }
            propose(change, title: entry.title, emoji: entry.emoji, day: day, start: start, duration: entry.duration)
        }
    }

    /// Reads one task from a line such as "Dentist tomorrow 14:00".
    public mutating func addTyped(_ text: String, defaultDuration: Int) {
        let spoken = SpokenTime(text, today: snapshot.now.day)
        let title = spoken.rest.isEmpty ? text.trimmingCharacters(in: .whitespacesAndNewlines) : spoken.rest
        guard !title.isEmpty else { return }
        let duration = spoken.duration ?? defaultDuration
        let time = spoken.times.first
        var day = spoken.days.first.map { max($0, snapshot.now.day) }
        if day == nil, let time {
            day = time > snapshot.now.minute ? snapshot.now.day : snapshot.now.day.adding(days: 1)
        }
        let start = day.flatMap { place(on: $0, wanted: time, duration: duration, isFixed: time != nil) }
        propose(.add(steps: [], repeats: nil), title: title, emoji: "📝", day: day, start: start, duration: duration)
    }

    // MARK: Placing

    /// A time the person named stays, even when it overlaps. Any other time moves to where there is room.
    private func place(on day: DayKey, wanted: Int?, duration: Int, isFixed: Bool, ignoring id: UUID? = nil) -> Int {
        if let wanted, isFixed { return wanted }
        let fallback = day == snapshot.now.day ? (snapshot.now.minute / 15 + 1) * 15 : 9 * 60
        return freeStart(on: day, from: wanted ?? fallback, duration: duration, ignoring: id)
            ?? freeStart(on: day, from: 0, duration: duration, ignoring: id)
            ?? min(max(wanted ?? fallback, day == snapshot.now.day ? fallback : 0), Timeline.minutesPerDay - 15)
    }

    private func freeStart(on day: DayKey, from: Int, duration: Int, ignoring id: UUID? = nil) -> Int? {
        let loaded = load(day)
        let others = PlannerSnapshot.Day(
            day: day, wake: loaded.wake, bedtime: loaded.bedtime,
            entries: loaded.entries.filter { id == nil || $0.taskID != id }
        )
        for free in others.freeTime(now: snapshot.now, adding: proposed(on: day).map(\.span), minimum: 5) {
            let start = max(free.start, from)
            if start + duration <= free.end { return start }
        }
        return nil
    }

    private func proposed(on day: DayKey) -> [(title: String, span: TimeSpan)] {
        proposals.compactMap { proposal in
            guard proposal.day == day, let start = proposal.start else { return nil }
            switch proposal.change {
            case .add, .schedule, .move: return (proposal.title, TimeSpan(start: start, end: start + proposal.duration))
            case .finish, .delete, .water: return nil
            }
        }
    }

    private mutating func propose(
        _ change: AssistantProposal.Change, title: String, emoji: String, day: DayKey?, start: Int?, duration: Int
    ) {
        var overlaps: String?
        let proposal = AssistantProposal(change: change, title: title, emoji: emoji, day: day, start: start, duration: duration)
        if let day, let start {
            switch change {
            case .add, .schedule, .move:
                let entries = load(day).entries.filter { $0.taskID == nil || $0.taskID != proposal.taskID }
                let taken = entries.compactMap { entry in entry.span.map { (title: entry.title, span: $0) } }
                overlaps = (taken + proposed(on: day))
                    .first { $0.span.start < start + duration && start < $0.span.end }?.title
            case .finish, .delete, .water: break
            }
        }
        proposals.append(AssistantProposal(
            change: change, title: title, emoji: emoji.first.map(String.init) ?? "📝", day: day, start: start,
            duration: duration, overlaps: overlaps
        ))
    }

    // MARK: Finding

    private func find(_ title: String, near days: [DayKey], skipsDone: Bool) -> PlannerSnapshot.Entry? {
        let wanted = days.flatMap { load($0).entries }
        let ahead = snapshot.days.filter { $0.day >= snapshot.now.day }.flatMap(\.entries)
        // The day the person named goes first, then the soonest, then what was missed.
        let groups = [wanted, load(snapshot.selected).entries, ahead, snapshot.missed, snapshot.reminders, snapshot.found]
        let all = groups.joined().filter { $0.taskID != nil && !(skipsDone && $0.isDone) }
        return Self.best(title, in: Array(all))
    }

    private func isEvent(_ title: String) -> Bool {
        let all = snapshot.days.flatMap(\.entries) + snapshot.found
        return Self.best(title, in: all.filter { $0.source == .event }) != nil
    }

    private static func best(_ title: String, in entries: [PlannerSnapshot.Entry]) -> PlannerSnapshot.Entry? {
        let wanted = plain(title)
        guard wanted.count > 1 else { return nil }
        return entries.first { plain($0.title) == wanted }
            ?? entries.first { entry in
                let name = plain(entry.title)
                return name.count > 2 && (" \(name) ".contains(" \(wanted) ") || " \(wanted) ".contains(" \(name) "))
            }
    }

    private static func isSame(_ first: String, _ second: String) -> Bool { plain(first) == plain(second) }

    /// Without capitals, accents and signs, so small differences don't matter.
    static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
            .split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    private static func clean(_ steps: [String]) -> [String] {
        steps.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static func minute(_ time: String) -> Int? {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return parts[0] * 60 + parts[1]
    }
}

extension AssistantProposal {
    public var taskID: UUID? {
        switch change {
        case .schedule(let id), .move(let id, _), .finish(let id), .delete(let id): id
        case .add, .water: nil
        }
    }
}

extension PlannerSnapshot {
    /// Words from a question that are worth looking up in the planner.
    public static func searchWords(in question: String) -> [String] {
        ProposalMaker.plain(question).split(separator: " ").map(String.init).filter { $0.count >= 4 && !common.contains($0) }
    }

    public static func matches(_ title: String, words: [String]) -> Bool {
        let name = ProposalMaker.plain(title).split(separator: " ")
        return words.contains { word in name.contains { $0.hasPrefix(word) || ($0.count >= 4 && word.hasPrefix($0)) } }
    }

    private static let common: Set<String> = [
        "what", "when", "where", "which", "have", "does", "with", "that", "this", "from", "about", "tomorrow", "today",
        "week", "next", "plan", "planned", "task", "tasks", "time", "free", "move", "delete", "help", "make", "need",
        "want", "please", "could", "should", "would", "wanneer", "welke", "waar", "hebben", "heeft", "voor", "naar",
        "mijn", "deze", "volgende", "morgen", "vandaag", "taak", "taken", "tijd", "vrij", "verplaats", "verwijder",
        "graag", "kunnen", "moet", "maken", "plannen", "staat", "gepland", "minuten", "minutes", "hour", "hours",
    ]
}
