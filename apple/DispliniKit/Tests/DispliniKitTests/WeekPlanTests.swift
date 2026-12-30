import Testing
@testable import DispliniKit

struct WeekPlanTests {
    private let work = WeekPlan.Block(
        name: "Work", start: 540, end: 1020, weekdays: [0, 1, 2, 3, 4], breaks: [TimeSpan(start: 720, end: 750)]
    )

    private func plan(_ blocks: [WeekPlan.Block], wake: Int = 420, bedtime: Int = 1380) -> WeekPlan {
        WeekPlan(blocks: blocks) { _ in TimeSpan(start: wake, end: bedtime) }
    }

    @Test func daysThatLookTheSameStandTogether() {
        let sport = WeekPlan.Block(name: "Workout", start: 1080, end: 1140, weekdays: [1, 3])
        let days = plan([sport, work]).days
        #expect(days.map(\.weekdays) == [[0, 2, 4], [1, 3], [5, 6]])
        #expect(days.map { $0.blocks.map(\.name) } == [["Work"], ["Work", "Workout"], []])
        #expect(days.map(\.freeMinutes) == [480, 420, 960])
    }

    @Test func aWeekWithoutAnythingIsFree() {
        let plan = plan([])
        #expect(plan.days.map(\.weekdays) == [[0, 1, 2, 3, 4, 5, 6]])
        #expect(plan.clashes.isEmpty)
    }

    @Test func overlapsAreFoundOncePerPair() {
        let sport = WeekPlan.Block(name: "Workout", start: 960, end: 1080, weekdays: [1, 5])
        let plan = plan([work, sport])
        #expect(plan.clashes.map(\.weekdays) == [[1]])
        #expect(plan.days.first { $0.weekdays == [1] }?.freeMinutes == 420, "Shared time counts once")
    }

    @Test func somethingInABreakDoesNotClash() {
        let walk = WeekPlan.Block(name: "Walk", start: 720, end: 750, weekdays: [0])
        #expect(plan([work, walk]).clashes.isEmpty)
    }

    @Test func aNightShiftReachesTheNextDay() {
        let night = WeekPlan.Block(name: "Night shift", start: 1320, end: 480, weekdays: [6])
        let early = WeekPlan.Block(name: "School", start: 450, end: 600, weekdays: [0])
        let plan = plan([night, early])
        #expect(plan.clashes.map(\.weekdays) == [[0]])
        #expect(plan.days.first { $0.weekdays == [0] }?.freeMinutes == 960 - 180)
        #expect(plan.days.first { $0.weekdays == [6] }?.freeMinutes == 960 - 60)
    }

    @Test func bedtimeCanBeAfterMidnight() {
        #expect(plan([], bedtime: 60).days[0].freeMinutes == 1080)
    }
}
