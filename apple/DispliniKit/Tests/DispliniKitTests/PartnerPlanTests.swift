import Foundation
import Testing
@testable import DispliniKit

struct PartnerPlanTests {
    private let today = DayKey("2026-12-30")!

    private func titles(_ plan: PartnerPlan, on index: Int = 0) -> [String] { plan.days[index].items.map(\.title) }

    @Test func showsAWeekOfTasks() {
        let dinner = PlannerTask(title: "Dinner", day: today)
        dinner.startMinute = 1080
        let walk = PlannerTask(title: "Walk", day: today.adding(days: -3))
        walk.repeatRule = .daily
        walk.startMinute = 480
        walk.setCompleted(true, on: today)
        let later = PlannerTask(title: "Later", day: today.adding(days: PartnerPlan.dayCount))
        let someday = PlannerTask(title: "Someday")
        let plan = PartnerPlan(name: "Sam", from: today, tasks: [dinner, walk, later, someday])
        #expect(plan.days.count == 7)
        #expect(titles(plan) == ["Walk", "Dinner"])
        #expect(plan.days[0].items.map(\.isDone) == [true, false])
        #expect(titles(plan, on: 6) == ["Walk"])
    }

    @Test func leavesOutWhatIsHidden() {
        let calendar = UUID()
        let gift = PlannerTask(title: "Buy a gift", day: today)
        let club = PlannerTask(title: "Club", day: today)
        club.calendarID = calendar
        let dinner = PlannerTask(title: "Dinner", day: today)
        let plan = PartnerPlan(name: "Sam", from: today, tasks: [gift, club, dinner], hidden: [gift.id, calendar])
        #expect(titles(plan) == ["Dinner"])
    }

    @Test func neverHoldsWorkoutsOrPrivateDetails() throws {
        let kinds: [WeeklyBlock.Kind] = [.work, .school, .workout]
        let blocks = kinds.map { kind in
            let block = WeeklyBlock(kind: kind, firstDay: today)
            block.name = kind.rawValue
            block.weekdays = Array(0...6)
            return block
        }
        let task = PlannerTask(title: "Dentist", day: today)
        task.notes = "secret note"
        task.placeName = "secret place"
        task.checklist = [ChecklistItem(text: "secret step")]
        let plan = PartnerPlan(name: "Sam", from: today, tasks: [task], schedules: blocks)
        #expect(Set(titles(plan)) == ["work", "school", "Dentist"])
        let json = String(decoding: try JSONEncoder().encode(plan), as: UTF8.self)
        #expect(!json.contains("secret"))
    }
}
