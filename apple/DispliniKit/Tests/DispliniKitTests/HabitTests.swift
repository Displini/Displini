import Foundation
import Testing
@testable import DispliniKit

struct HabitTests {
    /// A Monday.
    private let monday = DayKey("2026-11-30")!

    private func day(_ offset: Int) -> DayKey { monday.adding(days: offset) }

    private func log(
        _ plans: [HabitPlan], done: [Int], today: Int, pauses: [String] = [], weekStart: Int = 0
    ) -> HabitLog {
        HabitLog(
            start: monday, plans: plans, pauses: pauses, entries: done.map { "\(day($0).string)@1/1" },
            weekStart: weekStart, today: day(today)
        )
    }

    private func plan(_ kind: HabitPlan.Kind, from: Int = 0, _ change: (inout HabitPlan) -> Void = { _ in }) -> HabitPlan {
        var plan = HabitPlan(kind: kind)
        plan.from = day(from).string
        change(&plan)
        return plan
    }

    @Test func ordinalsGoBothWays() {
        for ordinal in DayKey("1999-12-30")!.ordinal...DayKey("2105-03-02")!.ordinal {
            #expect(DayKey(ordinal: ordinal).ordinal == ordinal)
        }
        #expect(DayKey(ordinal: DayKey("2028-02-29")!.ordinal).string == "2028-02-29")
    }

    @Test func everyDayCountsAndTodayIsStillOpen() {
        let daily = [plan(.weekdays)]
        #expect(log(daily, done: [0, 1, 2], today: 3).streak == HabitStreak(current: 3, best: 3))
        #expect(log(daily, done: [0, 1, 2, 3], today: 3).streak.current == 4)
        #expect(log(daily, done: [0, 1, 2], today: 4).streak == HabitStreak(current: 0, best: 3))
        // Filled in later.
        #expect(log(daily, done: [0, 1, 2, 4, 3], today: 4).streak.current == 5)
        #expect(log(daily, done: [], today: 0).streak == HabitStreak())
    }

    @Test func restDaysDoNotBreakIt() {
        let plans = [plan(.weekdays) { $0.weekdays = [0, 2, 4] }]
        let habit = log(plans, done: [0, 2, 4, 7], today: 8)
        #expect(habit.streak.current == 4)
        #expect(!habit.isShown(on: day(1)) && habit.isShown(on: day(9)))
        #expect(habit.state(on: day(1)) == .free && habit.state(on: day(7)) == .done)
        // Something extra counts too.
        #expect(log(plans, done: [0, 1, 2], today: 3).streak.current == 3)
        #expect(log(plans, done: [0], today: 3).state(on: day(2)) == .missed)
    }

    @Test func aBreakDoesNotBreakIt() {
        let daily = [plan(.weekdays)]
        let back = log(daily, done: [0, 1, 6], today: 6, pauses: ["\(day(2).string)/\(day(5).string)"])
        #expect(back.streak.current == 3)
        #expect(back.state(on: day(3)) == .paused)
        let away = log(daily, done: [0, 1], today: 20, pauses: ["\(day(2).string)/"])
        #expect(away.streak.current == 2)
        #expect(!away.isShown(on: day(20)) && away.alertDays(limit: 5).isEmpty)
    }

    @Test func timesAWeekCountInWeeks() {
        let plans = [plan(.perWeek) { $0.times = 3 }]
        // Two full weeks, and one of three in the third.
        let done = [0, 1, 5, 7, 9, 13, 14]
        let habit = log(plans, done: done, today: 15)
        #expect(habit.streak == HabitStreak(current: 2, best: 2))
        #expect(habit.isShown(on: day(2)) && !habit.isShown(on: day(6)))
        #expect(log(plans, done: done, today: 22).streak == HabitStreak(current: 0, best: 2))
        #expect(log(plans, done: done + [15, 20], today: 20).streak.current == 3)
        // The first week is short for someone whose week starts on Sunday, so it can't be missed.
        #expect(log(plans, done: [6, 7, 8], today: 13, weekStart: 6).streak.current == 1)
    }

    @Test func everySoOftenWaitsUntilItIsDone() {
        let plans = [plan(.every) { $0.interval = 3 }]
        let habit = log(plans, done: [0, 5], today: 7)
        #expect(habit.streak.current == 2)
        #expect(habit.isShown(on: day(6)) && habit.isShown(on: day(7)))
        #expect(!habit.isShown(on: day(8)) && habit.isShown(on: day(9)))
        #expect(!habit.isShown(on: day(1)) && habit.isShown(on: day(5)))
        #expect(habit.alertDays(limit: 2) == [day(9), day(12)])
        #expect(log(plans, done: [0], today: 6).streak == HabitStreak(current: 0, best: 1))
    }

    @Test func monthsKeepTheirDay() {
        var quarterly = HabitPlan(kind: .every)
        quarterly.interval = 1
        quarterly.unit = .month
        let habit = HabitLog(
            start: DayKey("2027-01-31")!, plans: [quarterly], pauses: [], entries: [], weekStart: 0,
            today: DayKey("2027-01-31")!
        )
        #expect(habit.alertDays(limit: 4).map(\.string) == ["2027-01-31", "2027-02-28", "2027-03-31", "2027-04-30"])
        quarterly.interval = 5
        quarterly.unit = .year
        let rare = HabitLog(
            start: DayKey("2020-02-29")!, plans: [quarterly], pauses: [], entries: ["2024-01-01@1/1", "2025-02-28@1/1"],
            weekStart: 0, today: DayKey("2026-01-01")!
        )
        #expect(rare.streak.current == 2)
    }

    @Test func anotherPlanKeepsTheStreak() {
        let weekdays = plan(.weekdays) { $0.weekdays = [0, 1, 2, 3, 4] }
        // Saturday joins in the second week. The Saturday before it was never asked for.
        let plans = [weekdays, plan(.weekdays, from: 7) { $0.weekdays = [0, 1, 2, 3, 4, 5] }]
        #expect(log(plans, done: [0, 1, 2, 3, 4, 7, 8], today: 9).streak.current == 7)
        // Weeks start counting again, and the week of the change can't be missed.
        let weekly = [weekdays, plan(.perWeek, from: 9)]
        #expect(log(weekly, done: [0, 1, 2, 3, 4, 7, 8, 9], today: 15).streak.current == 0)
        #expect(log(weekly, done: [0, 1, 9, 10, 11, 14, 15, 16], today: 17).streak == HabitStreak(current: 2, best: 2))
    }

    @Test func aHabitIsFilledInByTaps() {
        let habit = Habit(name: "Read", start: monday)
        habit.goal = 20
        habit.step = 10
        habit.add(on: monday)
        #expect(habit.count(on: monday) == 10 && !habit.isDone(on: monday))
        habit.add(on: monday)
        #expect(habit.isDone(on: monday) && habit.entries.count == 1)
        // A higher goal starts today.
        habit.setGoal(30, today: day(1))
        #expect(habit.isDone(on: monday))
        habit.setCount(20, on: day(1))
        #expect(!habit.isDone(on: day(1)))
        habit.setGoal(20, today: day(1))
        #expect(habit.isDone(on: day(1)))
        #expect(habit.log(today: day(1)).streak.current == 2)
        habit.setCount(0, on: day(1))
        #expect(habit.entries.count == 1)
    }

    @Test func yesterdayCanStillBeFilledIn() {
        let habit = Habit(name: "Run", start: day(4))
        habit.setDone(true, on: day(4))
        habit.setDone(true, on: day(3))
        #expect(habit.log(today: day(4)).streak.current == 2)
    }

    @Test func aNewPlanStartsToday() {
        let habit = Habit(name: "Run", start: monday)
        var weekly = HabitPlan(kind: .perWeek)
        habit.setPlan(weekly, today: monday)
        #expect(habit.plans.count == 1 && habit.plan.kind == .perWeek)
        habit.setDone(true, on: monday)
        weekly.times = 5
        habit.setPlan(weekly, today: day(3))
        #expect(habit.plans.count == 2)
        // Changing it back the same day leaves no trace.
        weekly.times = 3
        habit.setPlan(weekly, today: day(3))
        #expect(habit.plans.count == 1)
    }

    @Test func aBreakCanBeTakenBack() {
        let habit = Habit(name: "Run", start: monday)
        habit.setPaused(true, today: day(1))
        #expect(habit.isPaused)
        habit.setPaused(false, today: day(1))
        #expect(!habit.isPaused && habit.pauses.isEmpty)
        habit.setPaused(true, today: day(1))
        habit.setPaused(false, today: day(4))
        #expect(habit.pauses == ["\(day(1).string)/\(day(3).string)"])
    }
}
