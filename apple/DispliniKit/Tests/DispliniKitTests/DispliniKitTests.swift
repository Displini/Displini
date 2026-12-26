import Foundation
import Testing
@testable import DispliniKit

private func calendar(_ zone: String, firstWeekday: Int = 2) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    calendar.firstWeekday = firstWeekday
    return calendar
}

struct DayKeyTests {
    @Test func usesTheLocalDayNotTheUTCDay() {
        // 23:30 UTC on the 26th is already the 27th in Amsterdam.
        let date = Date(timeIntervalSince1970: 1_798_327_800)
        #expect(DayKey(date, calendar: calendar("UTC")).string == "2026-12-26")
        #expect(DayKey(date, calendar: calendar("Europe/Amsterdam")).string == "2026-12-27")
    }

    @Test func roundTripsThroughStorage() {
        let day = DayKey(year: 2026, month: 3, day: 9)
        #expect(day.string == "2026-03-09")
        #expect(DayKey(day.string) == day)
        #expect(DayKey("not a day") == nil)
        #expect(DayKey("2026-13-01") == nil)
    }

    @Test func movesAcrossClockChangesAndYears() {
        let amsterdam = calendar("Europe/Amsterdam")
        #expect(DayKey(year: 2026, month: 3, day: 28).adding(days: 1, calendar: amsterdam).string == "2026-03-29")
        #expect(DayKey(year: 2026, month: 3, day: 29).adding(days: 1, calendar: amsterdam).string == "2026-03-30")
        #expect(DayKey(year: 2026, month: 12, day: 31).adding(days: 1, calendar: amsterdam).string == "2027-01-01")
    }

    @Test func weekFollowsTheFirstWeekdaySetting() {
        let saturday = DayKey(year: 2026, month: 12, day: 26)
        let fromMonday = saturday.week(calendar: calendar("UTC", firstWeekday: 2))
        #expect(fromMonday.first?.string == "2026-12-21")
        #expect(fromMonday.last?.string == "2026-12-27")
        #expect(saturday.week(calendar: calendar("UTC", firstWeekday: 1)).first?.string == "2026-12-20")
    }
}

struct TimelineTests {
    private func item(_ start: Int, _ duration: Int) -> TimelineItem {
        TimelineItem(id: UUID().uuidString, start: start, duration: duration)
    }

    @Test func putsFreeTimeOnlyInLongGaps() {
        let rows = Timeline.rows(for: [item(600, 60), item(480, 60), item(720, 30)])
        // 8:00-9:00, one free hour, 10:00-11:00, one free hour, 12:00-12:30
        #expect(rows.map(\.start) == [480, 540, 600, 660, 720])
        #expect(rows.filter { $0.content == .freeTime }.count == 2)

        let close = Timeline.rows(for: [item(480, 60), item(599, 30)])
        #expect(close.map(\.id).count == 3)
        #expect(close[1].content == .shortBreak)
    }

    @Test func marksOverlapsAgainstTheLongestEarlierTask() {
        let long = item(480, 240), short = item(500, 10), later = item(600, 30), after = item(720, 30)
        let rows = Timeline.rows(for: [long, short, later, after])
        #expect(rows.map(\.content).filter { $0 != .shortBreak } == [
            .item(id: long.id, overlapsEarlier: false),
            .item(id: short.id, overlapsEarlier: true),
            .item(id: later.id, overlapsEarlier: true),
            .item(id: after.id, overlapsEarlier: false),
        ])
    }

    @Test func keepsTasksAtTheSameTimeInTheOrderTheyWereAdded() {
        let items = (0..<8).map {
            TimelineItem(id: UUID().uuidString, start: 600, duration: 60 - $0, createdAt: Date(timeIntervalSince1970: Double($0)))
        }
        let expected = items.map { $0.id }
        #expect(Timeline.rows(for: items.shuffled()).map(\.id) == expected)
    }

    @Test func suggestsTheFirstFreeStart() {
        let busy = [item(600, 30), item(660, 60)]
        #expect(Timeline.firstFreeStart(from: 540, duration: 30, among: busy) == 540)
        #expect(Timeline.firstFreeStart(from: 600, duration: 30, among: busy) == 630)
        #expect(Timeline.firstFreeStart(from: 600, duration: 45, among: busy) == 720)
        // Starting inside a task moves to its end.
        #expect(Timeline.firstFreeStart(from: 615, duration: 30, among: busy) == 630)
        // A full evening falls back to the requested time.
        #expect(Timeline.firstFreeStart(from: 1410, duration: 30, among: [item(1400, 40)]) == 1410)
    }

    @Test func stopsAtMidnight() {
        #expect(item(1410, 120).end == 1440)
    }

    @Test func placesWakeAndSleep() {
        let run = item(480, 60), late = item(1400, 20)
        let rows = Timeline.rows(for: [late, run], wake: 420, sleep: 1380)
        #expect(rows.map(\.content) == [
            .wake, .freeTime, .item(id: run.id, overlapsEarlier: false), .freeTime,
            .sleep, .shortBreak, .item(id: late.id, overlapsEarlier: false),
        ])
        // Every row starts where the one before it ended.
        for (row, next) in zip(rows, rows.dropFirst()) { #expect(row.end == next.start) }
        #expect(Timeline.rows(for: [], wake: 420, sleep: 1380).map(\.content) == [.wake, .freeTime, .sleep])
    }

    @Test func wakingDuringATaskAddsNoGap() {
        let night = item(400, 60)
        let rows = Timeline.rows(for: [night], wake: 420)
        #expect(rows.map(\.content) == [.item(id: night.id, overlapsEarlier: false), .wake])
    }

    @Test func reportsProgress() {
        let row = Timeline.rows(for: [item(600, 60)])[0]
        #expect(Timeline.progress(of: row, at: 590) == 0)
        #expect(Timeline.progress(of: row, at: 630) == 0.5)
        #expect(Timeline.progress(of: row, at: 700) == 1)
    }
}

struct DayMathTests {
    @Test func knowsTheWeekday() {
        #expect(DayKey(year: 2026, month: 12, day: 28).weekdayIndex == 0)
        #expect(DayKey(year: 2026, month: 12, day: 27).weekdayIndex == 6)
        #expect(DayKey(year: 2024, month: 2, day: 29).weekdayIndex == 3)
        #expect(DayKey(year: 2027, month: 1, day: 1).ordinal - DayKey(year: 2026, month: 1, day: 1).ordinal == 365)
    }

    @Test func monthGridHasWholeWeeks() {
        let grid = DayKey(year: 2026, month: 12, day: 26).monthGrid(calendar: calendar("Europe/Amsterdam"))
        #expect(grid.first?.string == "2026-11-30")
        #expect(grid.last?.string == "2027-01-03")
        #expect(grid.count == 35)
    }

    @Test func movesByMonth() {
        let end = DayKey(year: 2026, month: 12, day: 31)
        #expect(end.adding(months: 2).string == "2027-02-28")
        #expect(end.adding(months: -12).string == "2025-12-31")
        #expect(DayKey(year: 2026, month: 1, day: 5).adding(months: -1).string == "2025-12-05")
    }
}

struct ScheduleTests {
    private func days(_ rule: RepeatRule?, from start: String, count: Int, in range: Int = 800) -> [String] {
        let start = DayKey(start)!
        let schedule = Schedule(start: start, rule: rule)
        return (0..<range).map { start.adding(days: $0) }.filter(schedule.occurs).prefix(count).map(\.string)
    }

    @Test func repeats() {
        #expect(days(nil, from: "2026-12-26", count: 3) == ["2026-12-26"])
        #expect(days(.daily, from: "2026-12-31", count: 2) == ["2026-12-31", "2027-01-01"])
        #expect(days(.weekdays, from: "2026-12-25", count: 3) == ["2026-12-25", "2026-12-28", "2026-12-29"])
        #expect(days(.weekly, from: "2026-12-26", count: 3) == ["2026-12-26", "2027-01-02", "2027-01-09"])
    }

    @Test func shortMonthsUseTheirLastDay() {
        #expect(days(.monthly, from: "2027-01-31", count: 4) == ["2027-01-31", "2027-02-28", "2027-03-31", "2027-04-30"])
        #expect(days(.yearly, from: "2028-02-29", count: 2) == ["2028-02-29", "2029-02-28"])
    }

    @Test func respectsStartEndAndSkippedDays() {
        let start = DayKey("2026-12-26")!
        let schedule = Schedule(start: start, rule: .daily, end: DayKey("2026-12-29"), skipped: ["2026-12-27"])
        let result = (-2..<6).map { start.adding(days: $0) }.filter(schedule.occurs).map(\.string)
        #expect(result == ["2026-12-26", "2026-12-28", "2026-12-29"])
    }
}

struct ReminderTests {
    private let day = DayKey(year: 2027, month: 1, day: 1)

    @Test func firesBeforeTheTask() {
        let time = Reminder.fireTime(day: day, startMinute: 9 * 60, minutesBefore: 15)
        #expect(time == WallTime(day: day, minute: 8 * 60 + 45))
        #expect((time.components.hour, time.components.minute) == (8, 45))
        #expect(time.components.timeZone == nil)
    }

    @Test func crossesIntoThePreviousDay() {
        let eve = DayKey(year: 2026, month: 12, day: 31)
        #expect(Reminder.fireTime(day: day, startMinute: 10, minutesBefore: 30) == WallTime(day: eve, minute: 1420))
        #expect(Reminder.fireTime(day: day, startMinute: 0, minutesBefore: 1440) == WallTime(day: eve, minute: 0))
    }

    @Test func plansTheSoonestAlertsFirst() {
        let daily = AlertSource(id: "daily", schedule: Schedule(start: day, rule: .daily), startMinute: 600,
                                minutesBefore: 0, doneDays: ["2027-01-02"])
        let once = AlertSource(id: "once", schedule: Schedule(start: DayKey("2027-01-03")!), startMinute: 540,
                               minutesBefore: 1440, doneDays: [])
        let past = AlertSource(id: "past", schedule: Schedule(start: day), startMinute: 500,
                               minutesBefore: 0, doneDays: [])
        let alerts = Reminder.nextAlerts(for: [daily, once, past], after: WallTime(day: day, minute: 550), limit: 4)
        #expect(alerts.map(\.id) == ["daily@2027-01-01", "once@2027-01-03", "daily@2027-01-03", "daily@2027-01-04"])
    }
}
