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
        days: [WidgetDay(day: "2026-12-27", entries: entries, hiddenDone: 1, hiddenTotal: 2)],
        water: WidgetWater(day: "2026-12-27", ml: 500, goalMl: 2000, unit: .ml),
        colors: .standard
    )
}

struct WidgetSummaryTests {
    @Test func showsWhatIsNextBeforeWhatIsMissedOrDone() {
        let day = summary([
            entry("done", start: 480, isDone: true), entry("missed", start: 500), entry("over", start: 510, isCheckable: false),
            entry("all day"), entry("later", start: 900), entry("now", start: 590),
        ]).days[0]
        #expect(day.agenda(at: 600).map(\.id) == ["now", "later", "all day", "missed", "done"])
    }

    @Test func somethingWithoutALengthIsNotOverWhenItStarts() {
        let call = entry("call", start: 600, duration: 0)
        #expect(call.isGoingOn(at: 600))
        #expect(call.isOver(at: 601))
        #expect(!entry("all day").isOver(at: 1439))
    }

    @Test func countsHiddenItemsButNotAppointments() {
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
            WidgetChange(action: .drink(ml: 250, day: "2026-12-27")),
        ])
        #expect(changed.days[0].entries.map(\.isDone) == [true, false])
        #expect(changed.water.ml(on: "2026-12-27") == 750)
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
