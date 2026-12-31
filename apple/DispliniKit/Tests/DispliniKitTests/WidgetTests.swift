import Foundation
import Testing
@testable import DispliniKit

private func entry(
    _ id: String, start: Int? = nil, duration: Int = 30, isCheckable: Bool = true, isDone: Bool = false
) -> WidgetEntry {
    WidgetEntry(
        id: id, title: id, emoji: "📝", colorHex: "30C4FF",
        start: start, duration: duration, isCheckable: isCheckable, isDone: isDone
    )
}

private func summary(_ entries: [WidgetEntry]) -> WidgetSummary {
    WidgetSummary(
        days: [WidgetDay(day: "2026-12-27", entries: entries, doses: [entry("pill", isDone: true), entry("drops")])],
        reminders: [entry("milk")],
        water: WidgetWater(day: "2026-12-27", ml: 500, goalMl: 2000, unit: .ml),
        food: WidgetFood(day: "2026-12-27", calories: 900, calorieGoal: 2000, protein: 40, proteinGoal: 150),
        colors: .standard
    )
}

struct WidgetSummaryTests {
    @Test func showsWhatIsNextBeforeWhatIsMissedOrDone() {
        let day = summary([
            entry("done", start: 480, isDone: true), entry("missed", start: 500), entry("over", start: 510, isCheckable: false),
            entry("all day"), entry("later", start: 900), entry("now", start: 590),
        ]).days[0]
        #expect(day.entries.agenda(at: 600).map(\.id) == ["now", "later", "all day", "missed", "done"])
    }

    @Test func somethingWithoutALengthIsNotOverWhenItStarts() {
        let call = entry("call", start: 600, duration: 0)
        #expect(call.isGoingOn(at: 600))
        #expect(call.isOver(at: 601))
        #expect(!entry("all day").isOver(at: 1439))
    }

    @Test func countsMedicationButNotAppointments() {
        let day = summary([entry("a", isDone: true), entry("b"), entry("meeting", start: 60, isCheckable: false)]).days[0]
        #expect(day.done == 2)
        #expect(day.total == 4)
    }

    @Test func changesAtStartsAndEndsOfToday() {
        let day = summary([entry("a", start: 540), entry("b", start: 570), entry("late", start: 1430), entry("c")]).days[0]
        #expect(day.turningPoints(after: 540) == [570, 600, 1430])
    }

    @Test func appliesWhatWasDoneInAWidget() {
        let changed = summary([entry("a"), entry("b")]).applying([
            WidgetChange(action: .setDone(true, entryID: "a", day: "2026-12-27")),
            WidgetChange(action: .setDone(true, entryID: "gone", day: "2026-12-27")),
            WidgetChange(action: .setDone(true, entryID: "drops", day: "2026-12-27")),
            WidgetChange(action: .setDone(true, entryID: "milk", day: "2026-12-30")),
            WidgetChange(action: .drink(ml: 250, day: "2026-12-27")),
        ])
        #expect(changed.days[0].entries.map(\.isDone) == [true, false])
        #expect(changed.days[0].doses.map(\.isDone) == [true, true])
        // A reminder has no day, so it is done on whichever day it is ticked off.
        #expect(changed.reminders[0].isDone)
        #expect(changed.water.ml(on: "2026-12-27") == 750)
    }

    @Test func aCalendarStartsWithTheWholeDayAndLeavesOutWhatIsOver() {
        let day = [entry("later", start: 900), entry("over", start: 500), entry("holiday"), entry("now", start: 590)]
        #expect(day.schedule(after: 600).map(\.id) == ["holiday", "now", "later"])
    }

    @Test func countsTheDaysOfACycle() {
        let cycle = WidgetCycle(lastStart: "2026-12-20", nextStart: "2027-01-17")
        #expect(cycle.cycleDay(on: DayKey(year: 2026, month: 12, day: 28)) == 9)
        #expect(cycle.daysLeft(on: DayKey(year: 2026, month: 12, day: 28)) == 20)
        #expect(cycle.daysLeft(on: DayKey(year: 2027, month: 1, day: 19)) == -2)
    }

    @Test func foodStartsAtZeroOnANewDay() {
        #expect(summary([]).food.on("2026-12-27").calories == 900)
        #expect(summary([]).food.on("2026-12-28").calories == 0)
        #expect(summary([]).food.on("2026-12-28").calorieGoal == 2000)
    }

    @Test func everyLinkCanBeOpened() {
        for link in WidgetLink.allCases { #expect(WidgetLink(link.url) == link) }
        #expect(WidgetLink(URL(string: "https://water")!) == nil)
    }

    @Test func waterStartsAtZeroOnANewDay() {
        let changed = summary([]).applying([WidgetChange(action: .drink(ml: 250, day: "2026-12-28"))])
        #expect(summary([]).water.ml(on: "2026-12-28") == 0)
        #expect(changed.water.ml(on: "2026-12-28") == 250)
    }
}

struct WidgetStoreTests {
    private let store = WidgetStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))

    @Test func keepsChangesUntilTheAppCarriedThemOut() throws {
        #expect(store.summary() == nil)
        #expect(try store.write(summary([entry("a")])))
        #expect(try !store.write(summary([entry("a")])))

        let done = WidgetChange(action: .setDone(true, entryID: "a", day: "2026-12-27"))
        let undone = WidgetChange(
            createdAt: done.createdAt.addingTimeInterval(1), action: .setDone(false, entryID: "a", day: "2026-12-27")
        )
        try store.add(undone)
        try store.add(done)
        #expect(store.changes().map(\.id) == [done.id, undone.id])
        #expect(store.summary()?.days[0].entries[0].isDone == false)

        store.remove(undone)
        #expect(store.summary()?.days[0].entries[0].isDone == true)
        store.removeEverything()
        #expect(store.changes().isEmpty)
        #expect(store.summary() == nil)
    }
}
