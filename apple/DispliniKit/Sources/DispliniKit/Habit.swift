import Foundation
import SwiftData

/// Something someone wants to keep doing, with a goal for a day and a streak. See `HabitLog` for how it is counted.
///
/// Every property has a default and nothing is marked unique, because iCloud sync requires both.
@Model
public final class Habit {
    public var id: UUID = UUID()
    public var name: String = ""
    public var emoji: String = "🌱"
    public var colorHex: String = "30C4FF"
    public var notes: String = ""
    /// How much makes a day done: 1 for something to tick off, or a number such as 20 pages.
    public var goal: Int = 1
    /// What `goal` counts, such as "pages".
    public var unit: String = ""
    /// What one tap adds.
    public var step: Int = 1
    /// The first day, see `DayKey.string`.
    public var startString: String = ""
    /// The last one counts now.
    public internal(set) var plans: [HabitPlan] = []
    /// Breaks as `from/to`, without the last part when it is still going on.
    public internal(set) var pauses: [String] = []
    /// What was done, as `day@count/goal`.
    public internal(set) var entries: [String] = []
    /// Minutes after midnight, or nil for no reminder.
    public var alertMinute: Int?
    public var showsStreak: Bool = true
    public var createdAt: Date = Date()

    public init(name: String, start: DayKey) {
        self.name = name
        startString = start.string
        plans = [HabitPlan()]
    }

    public var start: DayKey {
        get { DayKey(startString) ?? DayKey(createdAt) }
        set { startString = newValue.string }
    }

    public func log(weekStart: Int = 0, today: DayKey) -> HabitLog {
        HabitLog(start: start, plans: plans, pauses: pauses, entries: entries, weekStart: weekStart, today: today)
    }

    // MARK: Progress

    public func count(on day: DayKey) -> Int {
        entries.last { $0.hasPrefix(day.string) }.flatMap(HabitLog.read)?.progress.count ?? 0
    }

    public func isDone(on day: DayKey) -> Bool {
        entries.last { $0.hasPrefix(day.string) }.flatMap(HabitLog.read)?.progress.isDone ?? false
    }

    public func daysDone(inMonthOf day: DayKey) -> Int {
        let month = day.string.prefix(8)
        return entries.filter { $0.hasPrefix(month) && HabitLog.read($0)?.progress.isDone == true }.count
    }

    /// Nothing done takes the day away. A day from before the start moves the start, or it wouldn't count.
    public func setCount(_ count: Int, on day: DayKey) {
        if count > 0, day < start { start = day }
        var new = entries.filter { !$0.hasPrefix(day.string) }
        if count > 0 { new.append(HabitLog.entry(.init(count: count, goal: max(goal, 1)), on: day)) }
        entries = new
    }

    public func setDone(_ done: Bool, on day: DayKey) { setCount(done ? max(goal, 1) : 0, on: day) }

    /// Adds one tap.
    public func add(on day: DayKey) { setCount(count(on: day) + max(step, 1), on: day) }

    // MARK: Plan

    public var plan: HabitPlan { plans.last ?? HabitPlan() }

    /// Changes how often from today on. What was done before keeps counting as it did.
    public func setPlan(_ plan: HabitPlan, today: DayKey) {
        var plan = plan
        plan.from = today.string
        var kept = plans
        if kept.count > 1, kept.last?.from == today.string { kept.removeLast() }
        if let last = kept.last, last.asksTheSame(as: plan) {
            plans = kept
            return
        }
        // Without an earlier day there is nothing to keep it for.
        if start >= today || !entries.contains(where: { $0 < today.string }) { kept = [] }
        plans = kept + [plan]
    }

    /// Changes the goal from today on.
    public func setGoal(_ goal: Int, today: DayKey) {
        self.goal = max(goal, 1)
        setCount(count(on: today), on: today)
    }

    // MARK: Breaks

    public var isPaused: Bool { pauses.last?.hasSuffix("/") ?? false }

    public func setPaused(_ paused: Bool, today: DayKey) {
        guard paused != isPaused else { return }
        if paused {
            pauses.append("\(today.string)/")
        } else if let from = pauses.popLast()?.dropLast(), from < today.string {
            pauses.append("\(from)/\(today.adding(days: -1).string)")
        }
    }
}
