import DispliniKit
import Foundation
import Testing

struct CalendarPageTests {
    private func day(_ string: String) -> DayKey { DayKey(string)! }

    @Test func pagesBetweenDays() {
        let start = day("2026-12-31")
        #expect(CalendarStep.day.pages(from: start, to: day("2027-01-02")) == 2)
        #expect(CalendarStep.threeDays.pages(from: start, to: day("2026-12-28")) == -1)
        #expect(CalendarStep.threeDays.pages(from: start, to: day("2027-01-01")) == nil)
        #expect(CalendarStep.month.pages(from: start, to: day("2027-02-01")) == 2)
        for step in [CalendarStep.day, .threeDays, .week, .month] {
            for number in [-3, 0, 1, 14] {
                #expect(step.pages(from: start, to: step.moving(start, by: number)) == number)
            }
        }
    }

    @Test func severalDaysAreOneBar() {
        let week = WeekLanes([["a"], ["b", "trip"], ["trip"], ["c", "trip"], [], [], []], room: 3)
        let trip = week.bars.first { $0.key == "trip" }
        #expect(trip?.day == 1)
        #expect(trip?.length == 3)
        #expect(trip?.lane == 0)
        #expect(week.bars.first { $0.key == "b" }?.lane == 1)
        #expect(week.bars.first { $0.key == "a" }?.lane == 0)
        #expect(week.hidden == [0, 0, 0, 0, 0, 0, 0])
    }

    @Test func whatHasNoRoomIsCounted() {
        let full = WeekLanes([["a", "b", "c", "d"], ["e", "f", "g"]], room: 3)
        #expect(full.hidden == [2, 0])
        #expect(full.bars.map(\.key) == ["a", "b", "e", "f", "g"])
        // A bar that doesn't fit on one of its days is left out on all of them, and counted there.
        let bars = WeekLanes([["x", "y", "z"], ["x", "y", "z", "w"]], room: 3)
        #expect(bars.hidden == [1, 2])
        #expect(bars.bars.map(\.key) == ["x", "y"])
    }

    @Test func longNamesTakeTwoLinesWhereThereIsRoom() {
        let days = [["trip", "a", "b"], ["trip", "a2", "b2", "c2"], ["a3"]]
        let week = WeekLanes(days, room: 5, long: ["a", "b", "a2", "b2", "c2", "trip"])
        func bar(_ key: String) -> [Int] { week.bars.first { $0.key == key }.map { [$0.lane, $0.lines] } ?? [] }
        #expect(bar("trip") == [0, 1])
        #expect(bar("a") == [1, 2])
        #expect(bar("b") == [3, 2])
        // The first one gets the only line that is left.
        #expect(bar("a2") == [1, 2])
        #expect(bar("b2") == [3, 1])
        #expect(bar("c2") == [4, 1])
        #expect(bar("a3") == [0, 1])
        // Nothing grows on a day where something is left out.
        let full = WeekLanes([["a", "b", "c"]], room: 2, long: ["a"])
        #expect(full.hidden == [2])
        #expect(full.bars.map(\.lines) == [1])
    }

    @Test func theSameNameOnLaterDaysIsAnotherBar() {
        let week = WeekLanes([["a"], [], ["a", "a"]], room: 2)
        #expect(week.bars.map(\.day) == [0, 2])
        #expect(week.bars.map(\.length) == [1, 1])
    }

    private var scroll: WeekScroll {
        var monday = Calendar(identifier: .gregorian)
        monday.firstWeekday = 2
        return WeekScroll(anchor: DayKey(year: 2026, month: 12, day: 31), weekHeight: 100, calendar: monday)
    }

    @Test func weeksOfTheMonthPageFollowEachOther() {
        let scroll = scroll, reach = WeekScroll.reach
        #expect(scroll.days(of: reach).first == DayKey(year: 2026, month: 12, day: 28))
        #expect(scroll.week(of: DayKey(year: 2027, month: 1, day: 3)) == reach)
        #expect(scroll.week(of: DayKey(year: 2027, month: 1, day: 4)) == reach + 1)
        #expect(scroll.week(of: DayKey(year: 2026, month: 12, day: 27)) == reach - 1)
        #expect(scroll.week(of: DayKey(year: 1900, month: 1, day: 1)) == 0)
        #expect(scroll.week(at: scroll.top(of: reach)) == reach)
    }

    @Test func monthPageStartsWithItsMonth() {
        let scroll = scroll
        for month in 1...12 {
            for day in [1, 15, 28] {
                let day = DayKey(year: 2027, month: month, day: day)
                let start = scroll.start(for: day, rows: 5)
                #expect(scroll.month(at: scroll.top(of: start)) == DayKey(year: 2027, month: month, day: 1))
                #expect((start..<(start + 5)).contains(scroll.week(of: day)))
            }
        }
        // August has six weeks here, so its last days need the page to start a week later.
        let last = DayKey(year: 2027, month: 8, day: 31)
        #expect(scroll.start(for: last, rows: 5) == scroll.week(of: last) - 4)
    }

    @Test func openDayMakesRoomBelowItsWeek() {
        var scroll = scroll
        let week = WeekScroll.reach, top = scroll.top(of: week)
        scroll.openWeek = week
        scroll.panelHeight = 250
        #expect(scroll.top(of: week) == top)
        #expect(scroll.top(of: week + 1) == top + 350)
        #expect(scroll.week(at: top + 200) == week)
        #expect(scroll.week(at: top + 350) == week + 1)
        // In sight already, below the page, above the page, and too high for the page.
        #expect(scroll.revealing(from: top - 100, viewport: 500) == top - 100)
        #expect(scroll.revealing(from: top - 400, viewport: 500) == top - 150)
        #expect(scroll.revealing(from: top + 50, viewport: 500) == top)
        #expect(scroll.revealing(from: top - 100, viewport: 300) == top)
    }
}
