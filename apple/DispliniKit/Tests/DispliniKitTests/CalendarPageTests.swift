import DispliniKit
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

    @Test func theSameNameOnLaterDaysIsAnotherBar() {
        let week = WeekLanes([["a"], [], ["a", "a"]], room: 2)
        #expect(week.bars.map(\.day) == [0, 2])
        #expect(week.bars.map(\.length) == [1, 1])
    }
}
