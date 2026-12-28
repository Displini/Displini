import Foundation
import Testing
@testable import DispliniKit

struct WatchPlanTests {
    private let day = DayKey(year: 2026, month: 12, day: 28)
    private let noon = Date(timeIntervalSince1970: 1_798_455_600)

    private func item(_ id: String, start: Int? = nil, title: String = "Task", isDone: Bool = false) -> WatchPlan.Item {
        WatchPlan.Item(id: id, title: title, emoji: "📝", colorHex: "30C4FF", start: start, duration: 30, isDone: isDone)
    }

    private func plan(_ items: [WatchPlan.Item], after seconds: Double = 0, handled: [UUID] = []) -> WatchPlan {
        WatchPlan(
            createdAt: noon.addingTimeInterval(seconds), days: [WatchPlan.Day(day, items: items)],
            accentHex: "30C4FF", usesHaptics: true, handledTicks: handled
        )
    }

    @Test func ordersADayWithTimelessItemsLast() {
        let items = plan([item("a"), item("b", start: 600), item("c", start: 480), item("d")]).items(on: day)
        #expect(items?.map(\.id) == ["c", "b", "a", "d"])
        #expect(plan([]).items(on: day.adding(days: 1)) == nil)
    }

    @Test func aTickShowsUntilThePhoneHasHandledIt() {
        let task = item("a")
        var state = WatchState(plan: plan([task]))
        let tick = state.setDone(true, task, on: day, at: noon)
        #expect(state.isDone(task, on: day))
        #expect(!state.isDone(task, on: day.adding(days: 1)))

        // The phone made this plan before it heard of the tick.
        state.receive(plan([task], after: 1))
        #expect(state.isDone(task, on: day))

        state.receive(plan([item("a", isDone: true)], after: 2, handled: [tick.id]))
        #expect(state.waiting.isEmpty)

        // From here the phone decides, also when it is undone there.
        state.receive(plan([task], after: 3, handled: [tick.id]))
        #expect(!state.isDone(task, on: day))
    }

    @Test func onlyTheLastTickOfAnItemWaits() {
        let task = item("a")
        var state = WatchState(plan: plan([task]))
        _ = state.setDone(true, task, on: day, at: noon)
        let last = state.setDone(false, task, on: day, at: noon.addingTimeInterval(1))
        #expect(state.waiting == [last])
    }

    @Test func ignoresAnOlderPlan() {
        var state = WatchState(plan: plan([item("new")], after: 5))
        state.receive(plan([item("old")]))
        #expect(state.plan?.items(on: day)?.map(\.id) == ["new"])
    }

    @Test func theLedgerAppliesATickOnceAndInOrder() {
        let first = WatchTick(itemID: "a", day: day, isDone: true, date: noon)
        let second = WatchTick(itemID: "a", day: day, isDone: false, date: noon.addingTimeInterval(1))
        let other = WatchTick(itemID: "a", day: day.adding(days: 1), isDone: true, date: noon)
        var ledger = TickLedger()
        let answers = [second, second, first, other].map { ledger.accept($0) }
        #expect(answers == [true, false, false, true])
        // The late one counts as handled too, or the watch would send it forever.
        #expect(ledger.handled == [second.id, first.id, other.id])
    }

    @Test func staysSmallEnoughToSend() throws {
        let many = (0..<100).map { item("\($0)", title: String(repeating: "Long title ", count: 20)) }
        var large = plan([])
        large.days = (0..<WatchPlan.dayCount).map { WatchPlan.Day(day.adding(days: $0), items: many) }
        let data = try large.encoded()
        #expect(data.count <= WatchPlan.maximumBytes)
        let received = try JSONDecoder().decode(WatchPlan.self, from: data)
        #expect(received.items(on: day)?.count == 100)
        #expect(received.days.count < WatchPlan.dayCount)
    }
}
