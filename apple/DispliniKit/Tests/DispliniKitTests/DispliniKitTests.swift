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
        TimelineItem(id: UUID(), start: start, duration: duration)
    }

    @Test func putsFreeTimeOnlyInLongGaps() {
        let rows = Timeline.rows(for: [item(600, 60), item(480, 60), item(720, 30)])
        // 8:00-9:00, one free hour, 10:00-11:00, one free hour, 12:00-12:30
        #expect(rows.map(\.start) == [480, 540, 600, 660, 720])
        #expect(rows.filter { $0.content == .freeTime }.count == 2)

        let close = Timeline.rows(for: [item(480, 60), item(599, 30)])
        #expect(close.count == 2)
    }

    @Test func marksOverlapsAgainstTheLongestEarlierTask() {
        let long = item(480, 240), short = item(500, 10), later = item(600, 30), after = item(720, 30)
        let rows = Timeline.rows(for: [long, short, later, after])
        #expect(rows.map(\.content) == [
            .task(id: long.id, overlapsEarlier: false),
            .task(id: short.id, overlapsEarlier: true),
            .task(id: later.id, overlapsEarlier: true),
            .task(id: after.id, overlapsEarlier: false),
        ])
    }

    @Test func keepsTasksAtTheSameTimeInTheOrderTheyWereAdded() {
        let items = (0..<8).map {
            TimelineItem(id: UUID(), start: 600, duration: 60 - $0, createdAt: Date(timeIntervalSince1970: Double($0)))
        }
        let expected = items.map { $0.id.uuidString }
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

    @Test func reportsProgress() {
        let row = Timeline.rows(for: [item(600, 60)])[0]
        #expect(Timeline.progress(of: row, at: 590) == 0)
        #expect(Timeline.progress(of: row, at: 630) == 0.5)
        #expect(Timeline.progress(of: row, at: 700) == 1)
    }
}

struct ReminderTests {
    private let day = DayKey(year: 2027, month: 1, day: 1)

    @Test func firesBeforeTheTask() {
        let time = Reminder.fireTime(day: day, startMinute: 9 * 60, minutesBefore: 15)
        #expect((time.day, time.hour, time.minute) == (1, 8, 45))
        #expect(time.timeZone == nil)
    }

    @Test func crossesIntoThePreviousDay() {
        let time = Reminder.fireTime(day: day, startMinute: 10, minutesBefore: 30)
        #expect((time.year, time.month, time.day) == (2026, 12, 31))
        #expect((time.hour, time.minute) == (23, 40))

        let dayBefore = Reminder.fireTime(day: day, startMinute: 0, minutesBefore: 1440)
        #expect((dayBefore.day, dayBefore.hour, dayBefore.minute) == (31, 0, 0))
    }
}
