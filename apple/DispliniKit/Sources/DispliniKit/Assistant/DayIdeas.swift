import Foundation

/// Something the assistant offers by itself, worked out from the planner without a language model.
public struct DayIdea: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Two things that can't both happen, by their titles.
        case clash(DayKey, String, String)
        /// Give what is still open a time today.
        case planToday(missed: Int, reminders: Int)
        /// Too much is left for the time there is.
        case makeRoom
        /// What this person often does on this weekday, and didn't plan.
        case usual([String])
        /// Tomorrow is empty and things are open.
        case prepareTomorrow(open: Int)
    }

    public let kind: Kind

    public var id: String {
        switch kind {
        case .clash: "clash"
        case .planToday: "planToday"
        case .makeRoom: "makeRoom"
        case .usual: "usual"
        case .prepareTomorrow: "prepareTomorrow"
        }
    }

    public init(_ kind: Kind) { self.kind = kind }
}

extension PlannerSnapshot {
    /// What is worth offering now, the most useful first. Empty when the day is fine as it is.
    public func ideas(usual: [Entry]) -> [DayIdea] {
        guard let today = days.first(where: { $0.day == now.day }) else { return [] }
        let free = today.freeTime(now: now).reduce(0) { $0 + $1.end - $1.start }
        let ahead = today.entries.filter { !$0.isDone && $0.start.map { $0 > now.minute } ?? false }
        let work = ahead.compactMap(\.span).reduce(0) { $0 + $1.end - $1.start }
        let canMove = ahead.contains { $0.taskID != nil && !$0.repeats }
        let open = missed.count + reminders.count
        var ideas: [DayIdea] = []

        if canMove, work >= 180, free < 60 { ideas.append(DayIdea(.makeRoom)) }
        let isEvening = now.minute >= 19 * 60
        if isEvening {
            let tomorrow = days.first { $0.day == now.day.adding(days: 1) }
            if open > 0, let tomorrow, !tomorrow.entries.contains(where: { $0.source != .tracker }) {
                ideas.append(DayIdea(.prepareTomorrow(open: open)))
            }
        } else if open > 0, free >= 120 {
            ideas.append(DayIdea(.planToday(missed: missed.count, reminders: reminders.count)))
        }
        if !isEvening, !usual.isEmpty, free >= 120 { ideas.append(DayIdea(.usual(usual.map(\.title)))) }
        return ideas
    }

    /// Finished tasks that came back on this weekday in at least three of the last five weeks, at their usual time.
    ///
    /// `planned` are the titles that are in the planner already.
    public static func usual(in history: [Entry], on day: DayKey, planned: [String], limit: Int = 2) -> [Entry] {
        let known = Set(planned.map(ProposalMaker.plain))
        let earlier = history.filter { entry in
            guard let past = entry.day, entry.isDone, !entry.repeats, entry.taskID != nil else { return false }
            let ago = day.ordinal - past.ordinal
            return ago > 0 && ago <= 35 && ago % 7 == 0
        }
        let groups = Dictionary(grouping: earlier) { ProposalMaker.plain($0.title) }
            .filter { !$0.key.isEmpty && !known.contains($0.key) && Set($0.value.compactMap(\.day)).count >= 3 }
        return groups.sorted { ($1.value.count, $0.key) < ($0.value.count, $1.key) }.prefix(limit).compactMap { _, entries in
            guard let last = entries.max(by: { $0.day!.ordinal < $1.day!.ordinal }) else { return nil }
            let starts = entries.compactMap(\.start).sorted()
            return Entry(
                source: last.source, title: last.title, emoji: last.emoji, day: day,
                start: starts.isEmpty ? nil : starts[starts.count / 2], duration: last.duration
            )
        }
    }
}

extension ProposalMaker {
    /// Takes one thing out of a clash: to a time that is free that day, or else to a quieter day. `freeStarts` are the
    /// free times by the title of what could move. What repeats or comes from a calendar stays, and something important
    /// only moves when the other one can't.
    public mutating func solveClash(on day: DayKey, titles: [String], freeStarts: [String: Int]) {
        let movable = load(day).entries.filter { entry in
            entry.taskID != nil && !entry.isDone && !entry.repeats && entry.start != nil && titles.contains(entry.title)
        }
        // The one that starts last goes, because the other one was probably there first.
        guard let entry = movable.last(where: { !$0.isImportant }) ?? movable.last, let id = entry.taskID else { return }
        if let start = freeStarts[entry.title] {
            propose(.move(id, from: day), title: entry.title, emoji: entry.emoji, day: day, start: start, duration: entry.duration)
        } else {
            moveLater(entry, from: day)
        }
    }

    /// Gives what is open a time on this day: important things first, a pause in between, and an hour that stays free.
    /// When today has no room left it plans tomorrow. Gives the day it became.
    @discardableResult
    public mutating func planDay(_ wanted: DayKey, usual: [PlannerSnapshot.Entry] = [], limit: Int = 5) -> DayKey {
        let day = max(wanted, snapshot.now.day)
        let open = snapshot.missed + snapshot.reminders
        let ordered = open.filter(\.isImportant) + open.filter { !$0.isImportant }
        fill(day, with: ordered, limit: limit)
        addUsual(usual, on: day)
        guard proposals.isEmpty, !open.isEmpty, day == snapshot.now.day else { return day }
        fill(day.adding(days: 1), with: ordered, limit: limit)
        return day.adding(days: 1)
    }

    /// Things without a task of their own yet, at the time they usually have.
    public mutating func addUsual(_ entries: [PlannerSnapshot.Entry], on day: DayKey) {
        for entry in entries {
            var start: Int?
            if let usual = entry.start {
                start = freeStart(on: day, from: usual, duration: entry.duration) ?? freeStart(on: day, from: 0, duration: entry.duration)
                if start == nil { continue }
            }
            propose(.add(steps: [], repeats: nil), title: entry.title, emoji: entry.emoji, day: day, start: start, duration: entry.duration)
        }
    }

    private mutating func fill(_ day: DayKey, with entries: [PlannerSnapshot.Entry], limit: Int) {
        let loaded = load(day)
        var room = loaded.freeTime(now: snapshot.now).reduce(0) { $0 + $1.end - $1.start } - 60
        let evening = min(loaded.bedtime, Timeline.minutesPerDay) - 60
        var from = 9 * 60
        for entry in entries {
            guard proposals.count < limit, let id = entry.taskID else { continue }
            let change = entry.day.map { AssistantProposal.Change.move(id, from: $0) } ?? .schedule(id)
            // It lasted all day before, so it needs no time.
            if entry.day != nil, entry.start == nil {
                propose(change, title: entry.title, emoji: entry.emoji, day: day, start: nil, duration: entry.duration)
                continue
            }
            guard entry.duration <= room,
                  let start = freeStart(on: day, from: from, duration: entry.duration, until: evening)
                    ?? freeStart(on: day, from: 0, duration: entry.duration, until: evening) else { continue }
            propose(change, title: entry.title, emoji: entry.emoji, day: day, start: start, duration: entry.duration)
            room -= entry.duration
            from = (start + entry.duration + 14) / 5 * 5
        }
    }
}

extension ReadyAnswers {
    /// The day as it becomes with the proposals in it, in order.
    public func plan(for day: PlannerSnapshot.Day, proposals: [AssistantProposal]) -> String {
        let kept = day.entries.filter { entry in
            !entry.isDone && entry.source != .tracker && (day.day > now.day || entry.span.map { $0.end > now.minute } ?? true)
        }
        let lines = kept.map { (start: $0.start ?? -1, title: $0.title, isNew: false) }
            + proposals.map { (start: $0.start ?? -1, title: $0.title, isNew: true) }
        let when = inSentence(name(day.day))
        guard !lines.isEmpty else {
            return isDutch
                ? "Er staat \(when) nog niets op je planning, en er staat niets open. Wat wil je doen? Typ het, dan zoek ik er tijd voor."
                : "Nothing is planned \(when), and nothing is open. What do you want to do? Type it, and I'll find time for it."
        }
        let rows = lines.sorted { $0.start < $1.start }.map { line in
            "• \(line.start < 0 ? "" : "\(clock(line.start))  ")\(line.title)\(line.isNew ? (isDutch ? " (nieuw)" : " (new)") : "")"
        }
        let title = isDutch ? "Zo kan \(when) eruitzien:" : "This is how \(when) could look:"
        let end = proposals.isEmpty
            ? (isDutch ? "Er past verder niets bij, of er staat niets meer open." : "There is nothing open that still fits.")
            : (isDutch ? "Er blijft tijd over om te pauzeren. Zal ik dit zo plannen?" : "That leaves time for breaks. Shall I plan it like this?")
        return ([proposals.isEmpty ? (isDutch ? "Dit staat er \(when):" : "This is on your list for \(when):") : title] + rows + [end]).joined(separator: "\n")
    }
}
