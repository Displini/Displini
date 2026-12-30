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

    public init(
        kind: Kind, title: String = "", emoji: String = "", day: String = "", time: String = "", minutes: Int = 0,
        steps: [String] = []
    ) {
        self.kind = kind
        self.title = title
        self.emoji = emoji
        self.day = day
        self.time = time
        self.minutes = minutes
        self.steps = steps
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
    /// The last day that is still in time.
    public let deadline: DayKey?
    /// The payday that it waits for.
    public let payday: DayKey?

    public init(
        change: Change, title: String, emoji: String, day: DayKey?, start: Int?, duration: Int, overlaps: String? = nil,
        deadline: DayKey? = nil, payday: DayKey? = nil
    ) {
        id = UUID()
        self.change = change
        self.title = title
        self.emoji = emoji
        self.day = day
        self.start = start
        self.duration = duration
        self.overlaps = overlaps
        self.deadline = deadline
        self.payday = payday
    }
}

/// Turns requests into proposals that fit the planner.
public struct ProposalMaker {
    /// Why a request became nothing.
    public enum Problem: Hashable, Sendable {
        case notFound(String)
        case isEvent(String)
        case alreadyPlanned(String)
        /// A move without a day or time to move to.
        case needsTime(String)
        case alreadyDone(String)
        /// The day is full.
        case noRoom(String)
        /// Someone wants to wait for their salary, and the day is not known.
        case needsPayday
        /// The salary comes after the deadline.
        case paydayTooLate(DayKey)
        /// It is not clear what the request is about.
        case nothing
        /// Someone finished something that is not in the planner.
        case nothingToFinish

        /// The task it is about.
        public var title: String? {
            switch self {
            case .notFound(let title), .isEvent(let title), .alreadyPlanned(let title), .needsTime(let title), .alreadyDone(let title), .noRoom(let title): title
            case .needsPayday, .paydayTooLate, .nothing, .nothingToFinish: nil
            }
        }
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

    /// The model decides what the person means. Days, times, lengths, repeats and amounts come from the person's own
    /// words, because a small model gets those wrong. `pending` are earlier proposals that were not accepted yet.
    public mutating func add(
        _ requests: [AssistantRequest], question: String, defaultDuration: Int, pending: [AssistantProposal] = []
    ) {
        let spoken = SpokenTime(question, today: snapshot.now.day)
        var requests = requests
        let adding = requests.filter { $0.kind == .addTask || $0.kind == .addReminder }
        var adds = adding.count
        // One thing on several days, which a model gives once or once for each day.
        var several: [DayKey] = []
        if let first = adding.first, adding.count == requests.count, adding.allSatisfy({ Self.isSame($0.title, first.title) }) {
            if spoken.listsDays {
                several = spoken.days
            } else if let count = spoken.perWeek, spoken.days.isEmpty {
                several = (0..<count).map { snapshot.now.day.adding(days: 1 + $0 * 7 / count) }
            }
            if !several.isEmpty { (requests, adds) = ([first], 1) }
        }
        // A birthday lasts all day and comes back every year.
        if adding.count == 1, requests.count == 1, spoken.days.count == 1, spoken.times.isEmpty, SpokenGoal.isBirthday(question) {
            return propose(.add(steps: [], repeats: .yearly), title: typedTitle(question), emoji: "🎂", day: max(spoken.days[0], snapshot.now.day),
                           start: nil, duration: defaultDuration)
        }
        for (index, request) in requests.prefix(8).enumerated() {
            var title = request.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard request.kind == .logWater || !title.isEmpty else { continue }
            switch request.kind {
            case .logWater:
                let ml = min(SpokenWater.milliliters(in: question) ?? SpokenWater.glass, 5000)
                guard ml > 0 else { continue }
                propose(.water(ml: ml), title: "", emoji: "💧", day: snapshot.now.day, start: nil, duration: 0)
            case .addTask, .addReminder:
                let read = SpokenTime(title, today: snapshot.now.day)
                if !read.times.isEmpty || read.deadline != nil || read.isAfterPayday, !read.rest.isEmpty { title = read.rest }
                title = title.prefix(1).uppercased() + title.dropFirst()
                for day in several.isEmpty ? [nil] : several.map(Optional.some) {
                    addNew(request, title: title, index: index, isOnly: adds == 1, on: day, spoken: spoken, defaultDuration: defaultDuration)
                }
            case .moveTask:
                move(title, spoken: spoken, pending: pending)
            case .finishTask, .deleteTask:
                change(title, isDelete: request.kind == .deleteTask, spoken: spoken)
            }
        }
        // Without a title, the model found no task that fits.
        if proposals.isEmpty, problems.isEmpty { problems.append(SpokenGoal(question) == .finish ? .nothingToFinish : .nothing) }
    }

    private mutating func addNew(
        _ request: AssistantRequest, title: String, index: Int, isOnly: Bool, on wanted: DayKey?, spoken: SpokenTime,
        defaultDuration: Int
    ) {
        let hasMoment = !spoken.days.isEmpty || !spoken.times.isEmpty || spoken.repeats != nil || wanted != nil
            || spoken.isBeforeBed || spoken.deadline != nil || spoken.isAfterPayday || spoken.latest != nil
        // "Remind me to call mom at 5" is a task, because it has a time.
        if request.kind == .addReminder, !hasMoment {
            guard !snapshot.reminders.contains(where: { Self.isSame($0.title, title) }) else {
                return problems.append(.alreadyPlanned(title))
            }
            return propose(.add(steps: Self.clean(request.steps), repeats: nil), title: title, emoji: request.emoji,
                           day: nil, start: nil, duration: defaultDuration)
        }

        if wanted == nil, spoken.days.isEmpty, spoken.times.isEmpty, spoken.repeats == nil, spoken.deadline != nil || spoken.isAfterPayday {
            let reminder = snapshot.reminders.first { Self.isSame($0.title, title) }
            let duration = spoken.duration ?? reminder?.duration ?? defaultDuration
            guard let moment = inTime(title, spoken: spoken, deadline: spoken.deadline, duration: duration) else { return }
            return propose(
                reminder?.taskID.map { .schedule($0) } ?? .add(steps: Self.clean(request.steps), repeats: nil),
                title: reminder?.title ?? title, emoji: reminder?.emoji ?? request.emoji, day: moment.day, start: moment.start,
                duration: duration, deadline: spoken.deadline, payday: moment.payday
            )
        }

        var time = Self.minute(request.time)
        var isFixed = false
        if spoken.times.count == 1, isOnly {
            time = spoken.times[0]
            isFixed = true
        } else if let suggested = time {
            isFixed = spoken.mentions(time: suggested)
        }
        if !isFixed { time = spoken.isSoon ? nil : Self.within(spoken.part, time) }
        var target = snapshot.selected
        if let wanted {
            target = wanted
        } else if spoken.days.count == 1 {
            target = spoken.days[0]
        } else if spoken.days.count > 1 {
            target = DayKey(request.day).flatMap { spoken.days.contains($0) ? $0 : nil } ?? spoken.days[min(index, spoken.days.count - 1)]
        } else if isFixed, let time, snapshot.selected <= snapshot.now.day, time <= snapshot.now.minute {
            // "At 8" said in the evening is about tomorrow, but "at 6" said in the afternoon is about tonight.
            if !(spoken.isVague && time + 12 * 60 > snapshot.now.minute) { target = snapshot.now.day.adding(days: 1) }
        }
        // "Each morning" said after breakfast starts tomorrow, not somewhere later today.
        if spoken.repeats != nil, !isFixed, wanted == nil, spoken.days.isEmpty, (time ?? 9 * 60) <= snapshot.now.minute {
            target = max(target, snapshot.now.day.adding(days: 1))
        }
        target = max(target, snapshot.now.day)
        if isFixed, spoken.isVague, let morning = time, target == snapshot.now.day, morning <= snapshot.now.minute,
           spoken.mentions(time: morning), morning < 12 * 60 {
            time = morning + 12 * 60
        }

        let reminder = wanted == nil ? snapshot.reminders.first { Self.isSame($0.title, title) } : nil
        let isPlanned = load(target).entries.contains { Self.isSame($0.title, title) && !$0.isDone }
            || proposals.contains { $0.day == target && Self.isSame($0.title, title) }
        guard !isPlanned || isFixed else { return problems.append(.alreadyPlanned(title)) }

        // The person's own length for new tasks. A small model gives a dentist two hours, so its guess only counts for a
        // project with steps, and never an extreme one.
        var duration = request.minutes > 0 && !request.steps.isEmpty ? min(max(request.minutes, 10), 2 * 60)
            : max(Self.usualLength(title) ?? 0, defaultDuration)
        if let spoken = spoken.duration, isOnly { duration = spoken } else if let reminder { duration = reminder.duration }
        let notBefore = spoken.part?.start ?? 0
        if !isFixed {
            // A length that the person didn't name can be shorter, but two things at once is no plan.
            let lengths = spoken.duration == nil && reminder == nil ? [duration, 45, 30].filter { $0 <= duration } : [duration]
            func fits(_ length: Int) -> Bool { freeStart(on: target, from: notBefore, duration: length) != nil }
            // Late in the evening, something without a day is for tomorrow.
            if target == snapshot.now.day, wanted == nil, spoken.days.isEmpty, spoken.part == nil, !spoken.isBeforeBed, !lengths.contains(where: fits) {
                target = target.adding(days: 1)
            }
            guard let fitting = lengths.first(where: fits) else {
                return problems.append(.noRoom(title))
            }
            duration = fitting
        }
        if let latest = spoken.latest, !isFixed {
            guard let start = freeStart(on: target, from: min(9 * 60, latest - duration), duration: duration, until: latest) else {
                return problems.append(.noRoom(title))
            }
            time = start
        }
        let late = spoken.isBeforeBed && !isFixed ? lastStart(on: target, duration: duration) : nil
        let start = late ?? place(on: target, wanted: time, duration: duration, isFixed: isFixed, notBefore: notBefore)
        if let reminder, let id = reminder.taskID, spoken.repeats == nil {
            propose(.schedule(id), title: reminder.title, emoji: reminder.emoji, day: target, start: start, duration: duration)
        } else {
            propose(.add(steps: Self.clean(request.steps), repeats: spoken.repeats), title: title,
                    emoji: request.emoji, day: target, start: start, duration: duration)
        }
    }

    /// For the few things that never fit in the usual length of a task.
    private static func usualLength(_ title: String) -> Int? {
        let words = Set(plain(title).split(separator: " ").map(String.init))
        if !words.isDisjoint(with: ["movie", "film", "cinema", "bioscoop", "concert", "flight", "vlucht", "party", "feest"]) { return 120 }
        if !words.isDisjoint(with: ["dinner", "diner", "borrel", "drinks", "bbq"]) { return 90 }
        return nil
    }

    /// Keeps a suggested time inside the part of the day that was named.
    private static func within(_ part: TimeSpan?, _ time: Int?) -> Int? {
        guard let part else { return time }
        return time.flatMap { $0 >= part.start && $0 < part.end ? $0 : nil } ?? part.start
    }

    private mutating func change(_ title: String, isDelete: Bool, spoken: SpokenTime) {
        guard let entry = find(title, near: spoken.days, skipsDone: !isDelete), let id = entry.taskID else {
            return problems.append(whyNotFound(title))
        }
        guard !proposals.contains(where: { $0.taskID == id && $0.day == entry.day }) else { return }
        propose(isDelete ? .delete(id) : .finish(id), title: entry.title, emoji: entry.emoji, day: entry.day,
                start: entry.start, duration: entry.duration)
    }

    private mutating func move(_ title: String, spoken: SpokenTime, pending: [AssistantProposal]) {
        if let earlier = pending.last(where: { Self.isSame($0.title, title) }) {
            // "Make it 45 minutes" keeps the time.
            let duration = spoken.duration ?? earlier.duration
            let deadline = spoken.deadline ?? earlier.deadline
            if spoken.days.isEmpty, spoken.times.isEmpty, spoken.deadline != nil || spoken.isAfterPayday || spoken.wantsOther {
                let without = spoken.wantsOther ? earlier.day : nil
                guard let moment = inTime(title, spoken: spoken, deadline: deadline, duration: duration, earlier: earlier.payday, without: without, ignoring: earlier.taskID)
                else { return }
                return propose(earlier.change, title: earlier.title, emoji: earlier.emoji, day: moment.day, start: moment.start,
                               duration: duration, deadline: deadline, payday: moment.payday)
            }
            let goal = goal(from: earlier.day, start: earlier.start, duration: duration, id: earlier.taskID, spoken: spoken)
            guard goal != nil || spoken.duration != nil else { return problems.append(.needsTime(title)) }
            return propose(earlier.change, title: earlier.title, emoji: earlier.emoji, day: goal?.day ?? earlier.day,
                           start: goal.map(\.start) ?? earlier.start, duration: duration, deadline: deadline)
        }
        // With two days, the first one says which task is meant.
        guard let entry = find(title, near: spoken.days, skipsDone: true), let id = entry.taskID else {
            return problems.append(whyNotFound(title))
        }
        guard !proposals.contains(where: { $0.taskID == id }) else { return }
        if spoken.days.isEmpty, spoken.times.isEmpty, spoken.deadline != nil || spoken.isAfterPayday || spoken.wantsOther {
            guard let moment = inTime(entry.title, spoken: spoken, deadline: spoken.deadline, duration: entry.duration, without: entry.day, ignoring: id)
            else { return }
            return propose(entry.day.map { .move(id, from: $0) } ?? .schedule(id), title: entry.title, emoji: entry.emoji,
                           day: moment.day, start: moment.start, duration: entry.duration, deadline: spoken.deadline, payday: moment.payday)
        }
        guard let goal = goal(from: entry.day, start: entry.start, duration: entry.duration, id: id, spoken: spoken),
              goal.day != entry.day || goal.start != entry.start
        else { return problems.append(.needsTime(entry.title)) }
        propose(entry.day.map { .move(id, from: $0) } ?? .schedule(id), title: entry.title, emoji: entry.emoji,
                day: goal.day, start: goal.start, duration: entry.duration)
    }

    /// Where the person wants something to go, or nil when they didn't say.
    private func goal(
        from day: DayKey?, start: Int?, duration: Int, id: UUID?, spoken: SpokenTime
    ) -> (day: DayKey, start: Int?)? {
        var time = spoken.times.last
        // "From 14:00 to 16:00" names where it was and where it goes.
        if let range = spoken.range, range.start == start { time = range.end }
        if time == nil, let shift = spoken.shift, let start {
            time = min(max(start + shift, 0), Timeline.minutesPerDay - 5)
        }
        if let shift = spoken.dayShift, spoken.days.isEmpty {
            let target = max((day ?? snapshot.now.day).adding(days: shift), snapshot.now.day)
            return (target, time ?? start)
        }
        guard time != nil || !spoken.days.isEmpty || spoken.part != nil else { return nil }
        let target = max(spoken.days.last ?? day ?? snapshot.selected, snapshot.now.day)
        if let time { return (target, time) }
        if let part = spoken.part {
            return (target, place(on: target, wanted: part.start, duration: duration, isFixed: false, ignoring: id, notBefore: part.start))
        }
        // Only another day: the task keeps its time, or stays all day.
        if day != nil, start == nil { return (target, nil) }
        if let start, target > snapshot.now.day || start > snapshot.now.minute { return (target, start) }
        return (target, place(on: target, wanted: nil, duration: duration, isFixed: false, ignoring: id))
    }

    // MARK: In time

    /// The day with the most room that is still in time, and after the next payday when that matters.
    private mutating func inTime(
        _ title: String, spoken: SpokenTime, deadline: DayKey?, duration: Int, earlier: DayKey? = nil, without: DayKey? = nil,
        ignoring id: UUID? = nil
    ) -> (day: DayKey, start: Int, payday: DayKey?)? {
        let today = snapshot.now.day
        var payday = earlier
        if spoken.isAfterPayday {
            payday = snapshot.payday
            guard payday != nil else {
                problems.append(.needsPayday)
                return nil
            }
        }
        var first = max(payday ?? today, today)
        let limit = deadline ?? first.adding(days: 6)
        if first > limit {
            problems.append(.paydayTooLate(first))
            (first, payday) = (today, nil)
        }
        var last = limit
        if deadline != nil {
            // Something for next month needs no day this week, and a few days to spare are useful.
            if payday == nil { first = max(first, limit.adding(days: -14)) }
            if limit.ordinal - first.ordinal >= 5 { last = limit.adding(days: -2) }
        }
        func moment(from first: DayKey, to last: DayKey) -> (day: DayKey, start: Int)? {
            let days = (0...max(last.ordinal - first.ordinal, 0)).map { first.adding(days: $0) }.filter { $0 != without }
            let planned = days.map { day in
                (day: day, minutes: minutes(on: day))
            }
            for day in planned.sorted(by: { ($0.minutes, $0.day.ordinal) < ($1.minutes, $1.day.ordinal) }).map(\.day) {
                let from = spoken.part?.start ?? 10 * 60
                if let start = freeStart(on: day, from: from, duration: duration, ignoring: id) ?? freeStart(on: day, from: 0, duration: duration, ignoring: id) {
                    return (day, start)
                }
            }
            return nil
        }
        // The days to spare don't matter when nothing else has room.
        guard let found = moment(from: first, to: last) ?? moment(from: max(payday ?? today, today), to: limit) else {
            problems.append(.noRoom(title))
            return nil
        }
        return (found.day, found.start, payday)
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

    /// Plans on a day, or on the day after today when today is full. Gives the day it became.
    @discardableResult
    public mutating func planSoon(_ entries: [PlannerSnapshot.Entry], on day: DayKey, limit: Int) -> DayKey {
        let day = max(day, snapshot.now.day)
        plan(entries, on: day, limit: limit)
        guard proposals.isEmpty, !entries.isEmpty, day == snapshot.now.day else { return day }
        plan(entries, on: day.adding(days: 1), limit: limit)
        return day.adding(days: 1)
    }

    /// Moves what can wait to the quietest day soon after this one. What overlaps goes first, then what takes longest.
    /// What repeats or comes from a calendar stays, and something important only moves when there is nothing else.
    public mutating func makeRoom(on day: DayKey, limit: Int = 3) {
        let entries = load(day).entries
        let movable = entries.filter { entry in
            entry.taskID != nil && !entry.isDone && !entry.repeats
                && (day > snapshot.now.day || entry.start.map { $0 > snapshot.now.minute } ?? true)
        }
        func overlaps(_ entry: PlannerSnapshot.Entry) -> Bool {
            guard let span = entry.span else { return false }
            return entries.contains { other in
                other != entry && !other.isDone && other.span.map { $0.start < span.end && span.start < $0.end } ?? false
            }
        }
        let ordered = movable.enumerated().sorted { first, second in
            let (one, two) = (overlaps(first.element), overlaps(second.element))
            if one != two { return one }
            let (length, other) = (first.element.start == nil ? 0 : first.element.duration, second.element.start == nil ? 0 : second.element.duration)
            return length == other ? first.offset < second.offset : length > other
        }.map(\.element)
        let canWait = ordered.filter { !$0.isImportant }
        for entry in canWait.isEmpty ? Array(ordered.prefix(1)) : Array(canWait.prefix(limit)) {
            moveLater(entry, from: day)
        }
    }

    /// To the quietest of the next three days that has room, or else a day soon after.
    mutating func moveLater(_ entry: PlannerSnapshot.Entry, from day: DayKey) {
        guard let id = entry.taskID else { return }
        let soon = (1...3).map { day.adding(days: $0) }.map { (day: $0, minutes: minutes(on: $0)) }
            .sorted { ($0.minutes, $0.day.ordinal) < ($1.minutes, $1.day.ordinal) }.map(\.day)
        for target in soon + (4...6).map({ day.adding(days: $0) }) {
            let start = entry.start.flatMap { start in
                freeStart(on: target, from: start, duration: entry.duration) ?? freeStart(on: target, from: 0, duration: entry.duration)
            }
            if entry.start != nil, start == nil { continue }
            propose(.move(id, from: day), title: entry.title, emoji: entry.emoji, day: target, start: start, duration: entry.duration)
            break
        }
    }

    /// Reads one task from a line such as "Dentist tomorrow 14:00".
    public mutating func addTyped(_ text: String, defaultDuration: Int) {
        let spoken = SpokenTime(text, today: snapshot.now.day)
        var title = spoken.rest.isEmpty ? text.trimmingCharacters(in: .whitespacesAndNewlines) : spoken.rest
        guard !title.isEmpty else { return }
        let duration = spoken.duration ?? defaultDuration
        if spoken.days.isEmpty, spoken.times.isEmpty, spoken.repeats == nil, spoken.deadline != nil || spoken.isAfterPayday {
            title = typedTitle(text)
            guard let moment = inTime(title, spoken: spoken, deadline: spoken.deadline, duration: duration) else { return }
            return propose(.add(steps: [], repeats: nil), title: title, emoji: "📝", day: moment.day, start: moment.start,
                           duration: duration, deadline: spoken.deadline, payday: moment.payday)
        }
        let time = spoken.times.first
        var day = spoken.days.first.map { max($0, snapshot.now.day) }
        if day == nil, let time {
            day = time > snapshot.now.minute ? snapshot.now.day : snapshot.now.day.adding(days: 1)
        }
        if day == nil, spoken.repeats != nil { day = snapshot.now.day }
        let start = day.flatMap { place(on: $0, wanted: time, duration: duration, isFixed: time != nil) }
        propose(.add(steps: [], repeats: spoken.repeats), title: title, emoji: "📝", day: day, start: start, duration: duration)
    }

    /// "Buy a present" from "I need to buy a present before 4 February".
    public func typedTitle(_ text: String) -> String {
        let opening = #"^(?:(?:please\s+)?(?:plan|add|remind me|a reminder)\s+(?:a reminder\s+)?(?:to\s+)?|i\s+(?:need|have|want)\s+to\s+|i\s+must\s+|ik\s+(?:moet|wil)\s+(?:nog\s+)?|herinner me(?: eraan)?\s+(?:om\s+)?)"#
        let rest = SpokenTime(text, today: snapshot.now.day).rest
        let short = rest.replacingOccurrences(of: opening, with: "", options: [.regularExpression, .caseInsensitive])
        let title = short.isEmpty ? text : short
        return title.prefix(1).uppercased() + title.dropFirst()
    }

    // MARK: Placing

    /// A time the person named stays, even when it overlaps. Any other time moves to where there is room.
    private func place(on day: DayKey, wanted: Int?, duration: Int, isFixed: Bool, ignoring id: UUID? = nil, notBefore: Int = 0) -> Int {
        if let wanted, isFixed { return wanted }
        let fallback = day == snapshot.now.day ? (snapshot.now.minute / 15 + 1) * 15 : 9 * 60
        return freeStart(on: day, from: wanted ?? fallback, duration: duration, ignoring: id)
            ?? freeStart(on: day, from: notBefore, duration: duration, ignoring: id)
            ?? min(max(wanted ?? fallback, day == snapshot.now.day ? fallback : 0), Timeline.minutesPerDay - 15)
    }

    /// The latest start that still ends before bed.
    private func lastStart(on day: DayKey, duration: Int) -> Int? {
        load(day).freeTime(now: snapshot.now, adding: proposed(on: day).map(\.span), minimum: duration).last.map { $0.end - duration }
    }

    func freeStart(on day: DayKey, from: Int, duration: Int, ignoring id: UUID? = nil, until: Int = .max) -> Int? {
        let loaded = load(day)
        let others = PlannerSnapshot.Day(
            day: day, wake: loaded.wake, bedtime: loaded.bedtime,
            entries: loaded.entries.filter { id == nil || $0.taskID != id }
        )
        for free in others.freeTime(now: snapshot.now, adding: proposed(on: day).map(\.span), minimum: 5) {
            let start = max(free.start, from)
            if start + duration <= min(free.end, until) { return start }
        }
        return nil
    }

    /// How much is on a day, with what was just proposed.
    private func minutes(on day: DayKey) -> Int {
        load(day).plannedMinutes + proposed(on: day).reduce(0) { $0 + $1.span.end - $1.span.start }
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

    mutating func propose(
        _ change: AssistantProposal.Change, title: String, emoji: String, day: DayKey?, start: Int?, duration: Int,
        deadline: DayKey? = nil, payday: DayKey? = nil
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
            change: change, title: title, emoji: Self.emoji(emoji), day: day, start: start,
            duration: duration, overlaps: overlaps, deadline: deadline,
            payday: payday
        ))
    }

    private static func emoji(_ text: String) -> String {
        // Models like warning signs for appointments.
        guard let first = text.first, let sign = first.unicodeScalars.first, !"⚠❗❓🚨✅❌".unicodeScalars.contains(sign),
              !first.isLetter, !first.isNumber else { return "📝" }
        return String(first)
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

    /// The titles that a request to change something can be about, most likely first.
    ///
    /// When the person used words from a title, only those are left.
    public static func candidates(in snapshot: PlannerSnapshot, for question: String, pending: [AssistantProposal] = []) -> [String] {
        let ahead = snapshot.days.filter { $0.day >= snapshot.now.day }.flatMap(\.entries).filter { $0.source != .tracker }
        let entries = ahead + snapshot.missed + snapshot.reminders + snapshot.found
        func unique(_ titles: [String]) -> [String] {
            var seen: Set<String> = []
            return titles.filter { !plain($0).isEmpty && seen.insert(plain($0)).inserted }
        }
        let titles = unique(pending.map(\.title) + entries.filter { !$0.isDone }.map(\.title))
        // Someone can also name a task that is done already, and then no other task will do.
        let named = unique(pending.map(\.title) + entries.map(\.title)).filter { isNamed($0, in: question) }
        return Array((named.isEmpty ? titles : named).prefix(40))
    }

    /// Whether the question has a word from one of these titles.
    public static func names(_ titles: [String], in question: String) -> Bool {
        titles.contains { isNamed($0, in: question) }
    }

    private static func isNamed(_ title: String, in question: String) -> Bool {
        let words = plain(question).split(separator: " ").map(String.init).filter { $0.count > 2 && !PlannerSnapshot.isCommon($0) }
        return plain(title).split(separator: " ").map(String.init).contains { word in
            // "Pianoles" is about "Piano lesson", and "workouts" about "Workout".
            words.contains { asked in
                asked == word || (min(asked.count, word.count) >= 5 && (asked.hasPrefix(word) || word.hasPrefix(asked)))
                    || stems(asked).contains(word) || stems(word).contains(asked)
            }
        }
    }

    /// "Running" is about "Run", and "cleaning" about "Clean".
    private static func stems(_ word: String) -> [String] {
        guard word.count > 5, word.hasSuffix("ing") else { return [] }
        let stem = String(word.dropLast(3))
        return stem.suffix(2).first == stem.last ? [stem, String(stem.dropLast())] : [stem, stem + "e"]
    }

    private func whyNotFound(_ title: String) -> Problem {
        if isEvent(title) { return .isEvent(title) }
        return find(title, near: [], skipsDone: false).map { .alreadyDone($0.title) } ?? .notFound(title)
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

    static func isCommon(_ word: String) -> Bool { common.contains(word) }

    private static let common: Set<String> = [
        "the", "and", "for", "het", "een", "met", "van", "can", "you", "did", "done", "finished", "klaar", "gedaan",
        "naar", "add", "zet", "remove", "schrap", "later", "earlier", "eerder", "call", "days", "dagen",
        "what", "when", "where", "which", "have", "does", "with", "that", "this", "from", "about", "tomorrow", "today",
        "week", "next", "plan", "planned", "task", "tasks", "time", "free", "move", "delete", "help", "make", "need",
        "want", "please", "could", "should", "would", "wanneer", "welke", "waar", "hebben", "heeft", "voor", "naar",
        "mijn", "deze", "volgende", "morgen", "vandaag", "taak", "taken", "tijd", "vrij", "verplaats", "verwijder",
        "graag", "kunnen", "moet", "maken", "plannen", "staat", "gepland", "minuten", "minutes", "hour", "hours",
        // Words that say when, which also start many titles.
        "morning", "afternoon", "evening", "night", "tonight", "ochtend", "middag", "avond", "vanavond", "vanmiddag",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "maandag", "dinsdag", "woensdag",
        "donderdag", "vrijdag", "zaterdag", "zondag", "weekend",
    ]
}
