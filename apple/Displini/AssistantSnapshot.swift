import DispliniKit
import Foundation
import SwiftData

/// Reads the planner for the assistant: tasks, connected calendars and trackers.
///
/// Medication, the cycle and what someone wrote in the journal stay out.
@MainActor
final class AssistantSnapshot {
    private let calendar: CalendarStore
    private let context: ModelContext
    private let tasks: [PlannerTask]
    private let trackers: TrackerData
    private var loaded: [DayKey: PlannerSnapshot.Day] = [:]
    private let today = DayKey(Date())

    init(calendar: CalendarStore, context: ModelContext) {
        self.calendar = calendar
        self.context = context
        tasks = (try? context.fetch(FetchDescriptor<PlannerTask>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        trackers = TrackerData(context: context)
    }

    var now: WallTime { WallTime(day: today, minute: TimeText.minute(of: Date())) }

    /// `titles` were talked about before, so "move it" also finds something weeks ahead.
    func read(question: String, about titles: [String] = [], selected: DayKey) -> PlannerSnapshot {
        let named = SpokenTime(question, today: today).days.prefix(4)
        let days = Set((0..<7).map { today.adding(days: $0) } + [selected] + named)
        let words = PlannerSnapshot.searchWords(in: question)
        return PlannerSnapshot(
            now: now,
            selected: selected,
            days: days.map(day),
            reminders: reminders,
            missed: missed,
            found: words.isEmpty && titles.isEmpty ? [] : search(words, titles: Set(titles), outside: days),
            facts: facts,
            payday: trackers.payday.flatMap { pay in
                (0..<62).map { today.adding(days: $0) }.first { pay.frequency.isPayday($0, first: pay.first) }
            }
        )
    }

    func day(_ key: DayKey) -> PlannerSnapshot.Day {
        if let known = loaded[key] { return known }
        let planned = tasks.filter { $0.occurs(on: key) }.map { entry($0, on: key) }
        let events = calendar.entries(on: key).map(entry)
        let tracked = trackers.items(on: key)
            .filter { $0.feature != .cycle && $0.feature != .medication }
            .map { item in
                PlannerSnapshot.Entry(
                    source: .tracker, title: item.title, emoji: item.emoji, day: key, start: item.start,
                    duration: item.duration, isDone: item.isDone(on: key)
                )
            }
        let sleep = trackers.sleepPlan(on: key)
        let result = PlannerSnapshot.Day(
            day: key, wake: sleep.wake, bedtime: sleep.bedtime, entries: planned + events + tracked
        )
        loaded[key] = result
        return result
    }

    var reminders: [PlannerSnapshot.Entry] {
        tasks.filter { $0.day == nil && $0.completedAt == nil }.map { entry($0, on: nil) }
    }

    /// The newest first, like on the Reminders tab.
    var missed: [PlannerSnapshot.Entry] {
        tasks
            .filter { task in
                task.repeatRule == nil && task.completedAt == nil && task.day.map { $0 < today } ?? false
            }
            .sorted { $0.dayString > $1.dayString }
            .map { entry($0, on: $0.day) }
    }

    /// The first thing that still clashes in the coming week, leaving out what the person chose to keep.
    func nextClash() -> DayClash? {
        let accepted = UserDefaults.standard.string(forKey: Setting.acceptedClashes) ?? ""
        for day in (0..<7).map({ today.adding(days: $0) }) {
            let items = tasks.filter { $0.occurs(on: day) }.map { AgendaItem(.task($0)) }
                + calendar.entries(on: day).map { AgendaItem(.event($0)) }
                + trackers.items(on: day).map { AgendaItem(.tracker($0)) }
            if let clash = ClashFinder.find(on: day, among: items, sleep: trackers.sleepPlan(on: day), accepted: accepted).first {
                return clash
            }
        }
        return nil
    }

    /// What someone often does on this weekday and didn't plan for the coming week.
    func usual(on day: DayKey) -> [PlannerSnapshot.Entry] {
        let history = tasks.compactMap { task in task.day.map { entry(task, on: $0) } }
        let coming = (0..<7).flatMap { self.day(today.adding(days: $0)).entries }
        return PlannerSnapshot.usual(in: history, on: day, planned: (coming + reminders + missed).map(\.title))
    }

    /// Finds things such as "dentist" up to three months ahead and a month back.
    private func search(_ words: [String], titles wanted: Set<String>, outside shown: Set<DayKey>) -> [PlannerSnapshot.Entry] {
        let range = ((-30)...90).map { today.adding(days: $0) }
        let events = calendar.entries(on: range)
        var titles: Set<String> = []
        var found: [PlannerSnapshot.Entry] = []
        // What is coming is worth more than what has been, and the first of a repeating thing is enough.
        for day in range.filter({ $0 >= today }) + range.filter({ $0 < today }).reversed() where !shown.contains(day) {
            let entries = tasks.filter { $0.occurs(on: day) }.map { entry($0, on: day) }
                + (events[day] ?? []).map { event in entry(event).on(day) }
            for entry in entries where wanted.contains(entry.title) || PlannerSnapshot.matches(entry.title, words: words) {
                if titles.insert(entry.title).inserted { found.append(entry) }
            }
            if found.count >= 10 { break }
        }
        return found
    }

    private func entry(_ task: PlannerTask, on day: DayKey?) -> PlannerSnapshot.Entry {
        PlannerSnapshot.Entry(
            source: .task(task.id), title: task.title, emoji: task.emoji, day: day, start: task.startMinute,
            duration: task.durationMinutes, isDone: task.isCompleted(on: day), isImportant: task.isImportant,
            repeats: task.repeatRule != nil
        )
    }

    private func entry(_ event: CalendarEntry) -> PlannerSnapshot.Entry {
        PlannerSnapshot.Entry(
            source: .event, title: event.title, day: nil, start: event.isAllDay ? nil : event.start,
            duration: event.end - event.start
        )
    }

    // MARK: Trackers

    /// Only trackers that are in use. Averages count the days with an entry.
    private var facts: [String] {
        let settings = UserDefaults.standard
        let week = Set((0..<7).map { today.adding(days: -$0).string })
        var lines: [String] = []

        let counts = weekCounts
        if counts.planned > 0 { lines.append("Tasks in the last 7 days: \(counts.done) of \(counts.planned) done") }

        let drinks = all(WaterDrink.self).filter { week.contains($0.dayString) }
        if !drinks.isEmpty || settings.bool(forKey: Setting.showsWater) {
            let perDay = total(drinks, day: \.dayString, amount: \.ml)
            lines.append("Water: \(perDay[today.string] ?? 0) ml today, goal \(settings.integer(forKey: Setting.waterGoalMl)) ml"
                + average(perDay, unit: "ml"))
        }
        let steps = all(StepDay.self).filter { week.contains($0.dayString) }
        if !steps.isEmpty {
            let perDay = total(steps, day: \.dayString, amount: \.total)
            lines.append("Steps: \(perDay[today.string] ?? 0) today, goal \(settings.integer(forKey: Setting.stepGoal))"
                + average(perDay, unit: "steps"))
        }
        let meals = all(Meal.self).filter { week.contains($0.dayString) }
        if !meals.isEmpty {
            let perDay = total(meals, day: \.dayString, amount: \.calories)
            lines.append("Food: \(perDay[today.string] ?? 0) kcal today, goal \(settings.integer(forKey: Setting.calorieGoal)) kcal"
                + average(perDay, unit: "kcal"))
        }
        let workouts = trackers.blocks.filter { $0.kind == .workout }
        if !workouts.isEmpty {
            let done = workouts.reduce(0) { $0 + $1.doneDays.filter(week.contains).count }
            lines.append("Workouts done in the last 7 days: \(done)")
        }
        let sleep = trackers.sleepPlan(on: today)
        lines.append("Sleep plan today: up at \(Self.clock(sleep.wake)), to bed at \(Self.clock(sleep.bedtime))")
        return lines
    }

    var week: ReadyAnswers.Week {
        let settings = UserDefaults.standard
        let days = Set((0..<7).map { today.adding(days: -$0).string })
        func average(_ perDay: [String: Int], goal key: String) -> ReadyAnswers.Week.Average? {
            guard !perDay.isEmpty else { return nil }
            return .init(average: perDay.values.reduce(0, +) / perDay.count, goal: settings.integer(forKey: key), today: perDay[today.string] ?? 0)
        }
        var week = ReadyAnswers.Week()
        (week.planned, week.done) = weekCounts
        week.workouts = trackers.blocks.filter { $0.kind == .workout }.reduce(0) { $0 + $1.doneDays.filter(days.contains).count }
        week.water = average(
            total(all(WaterDrink.self).filter { days.contains($0.dayString) }, day: \.dayString, amount: \.ml),
            goal: Setting.waterGoalMl
        )
        week.steps = average(
            total(all(StepDay.self).filter { days.contains($0.dayString) }, day: \.dayString, amount: \.total),
            goal: Setting.stepGoal
        )
        week.food = average(
            total(all(Meal.self).filter { days.contains($0.dayString) }, day: \.dayString, amount: \.calories),
            goal: Setting.calorieGoal
        )
        return week
    }

    /// Tasks planned and done today and on the six days before. A task that still has to start doesn't count yet.
    private var weekCounts: (planned: Int, done: Int) {
        (0..<7).map { today.adding(days: -$0) }.reduce(into: (planned: 0, done: 0)) { counts, day in
            let onDay = tasks.filter { task in
                task.occurs(on: day) && (day < today || task.isCompleted(on: day)
                    || task.startMinute.map { $0 + task.durationMinutes <= now.minute } ?? false)
            }
            counts.planned += onDay.count
            counts.done += onDay.filter { $0.isCompleted(on: day) }.count
        }
    }

    private func all<Model: PersistentModel>(_ type: Model.Type) -> [Model] {
        (try? context.fetch(FetchDescriptor<Model>())) ?? []
    }

    private func total<Model>(_ items: [Model], day: (Model) -> String, amount: (Model) -> Int) -> [String: Int] {
        items.reduce(into: [:]) { $0[day($1), default: 0] += amount($1) }
    }

    private func average(_ perDay: [String: Int], unit: String) -> String {
        perDay.isEmpty ? "" : ", average \(perDay.values.reduce(0, +) / perDay.count) \(unit) a day this week"
    }

    private static func clock(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60 % 24, minute % 60)
    }
}

private extension PlannerSnapshot.Entry {
    func on(_ day: DayKey) -> Self {
        Self(source: source, title: title, emoji: emoji, day: day, start: start, duration: duration,
             isDone: isDone, isImportant: isImportant, repeats: repeats)
    }
}
