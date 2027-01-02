import DispliniKit
import SwiftData
import SwiftUI

/// Totals for one month, up to today.
struct StatisticsView: View {
    @Environment(DaySelection.self) private var selection
    @Query private var tasks: [PlannerTask]
    @Query private var medications: [Medication]
    @Query private var blocks: [WeeklyBlock]
    @Query private var meals: [Meal]
    @Query private var drinks: [WaterDrink]
    @Query private var entries: [JournalEntry]
    @Query private var stepDays: [StepDay]
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @AppStorage(Setting.waterUnit) private var unit = WaterUnit.ml
    @State private var monthsBack = 0

    var body: some View {
        let month = selection.today.adding(months: -monthsBack)
        let prefix = String(month.string.prefix(7))
        CardList {
            Section {
                HStack {
                    Button("Previous month", systemImage: "chevron.left") { monthsBack += 1 }
                    Spacer()
                    Text(month.date().formatted(.dateTime.month(.wide).year())).font(.headline)
                    Spacer()
                    Button("Next month", systemImage: "chevron.right") { monthsBack -= 1 }.disabled(monthsBack == 0)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(RoomyButtonStyle())
            }
            taskSection(month: month)
            if !habits.isEmpty {
                Section("Habits") {
                    ForEach(habits) { habit in
                        let days = habit.daysDone(inMonthOf: month)
                        LabeledContent("\(habit.emoji) \(habit.name)") {
                            Text(days == 1 ? "1 day" : "\(days) days").rolls(days)
                        }
                    }
                }
            }
            foodSection(meals.filter { $0.dayString.hasPrefix(prefix) })
            waterSection(drinks.filter { $0.dayString.hasPrefix(prefix) })
            stepsSection(stepDays.filter { $0.dayString.hasPrefix(prefix) && $0.total > 0 })
            Section("Health and rest") {
                row("Medication taken", medications.reduce(0) { $0 + $1.taken.filter { $0.hasPrefix(prefix) }.count })
                row("Workouts done", blocks.filter { $0.kind == .workout }
                    .reduce(0) { $0 + $1.doneDays.filter { $0.hasPrefix(prefix) }.count })
                row("Journal entries", entries.filter { $0.dayString.hasPrefix(prefix) }.count)
            }
        }
        .pageLook()
        .navigationTitle("Statistics")
    }

    private func taskSection(month: DayKey) -> some View {
        let days = month.monthGrid().filter { $0.month == month.month && $0 <= selection.today }
        let tasks = TaskIndex(tasks)
        var planned = 0, done = 0
        for day in days {
            let dayTasks = tasks.on(day)
            planned += dayTasks.count
            done += dayTasks.filter { $0.isCompleted(on: day) }.count
        }
        return Section("Tasks") {
            row("Planned", planned)
            row("Completed", done)
            LabeledContent("Completion rate") {
                Text(planned == 0
                     ? "–" : (Double(done) / Double(planned)).formatted(.percent.precision(.fractionLength(0))))
                    .rolls(planned == 0 ? 0 : done * 100 / planned)
            }
        }
    }

    private func foodSection(_ meals: [Meal]) -> some View {
        let days = Set(meals.map(\.dayString)).count
        return Section("Food") {
            row("Meals logged", meals.count)
            average("Calories per day", total: meals.reduce(0) { $0 + $1.calories }, days: days, unit: "kcal")
            average("Calories from drinks", total: meals.reduce(0) { $0 + ($1.isDrink ? $1.calories : 0) }, days: days, unit: "kcal")
            average("Protein per day", total: meals.reduce(0) { $0 + $1.protein }, days: days, unit: "g")
        }
    }

    private func waterSection(_ drinks: [WaterDrink]) -> some View {
        let total = unit.amount(fromMl: drinks.reduce(0) { $0 + $1.ml })
        return Section {
            LabeledContent("Total") { Text("\(total.formatted()) \(unit.rawValue)").rolls(total) }
            average("Average per day", total: total, days: Set(drinks.map(\.dayString)).count, unit: unit.rawValue)
        } header: {
            Text("Water")
        } footer: {
            Text("Averages count only the days you logged something.")
        }
    }

    private func stepsSection(_ days: [StepDay]) -> some View {
        let total = days.reduce(0) { $0 + $1.total }
        return Section("Steps") {
            row("Total", total)
            average("Average per day", total: total, days: days.count, unit: String(localized: "steps"))
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: Int) -> some View {
        LabeledContent(title) { Text(value.formatted()).rolls(value) }
    }

    private func average(_ title: LocalizedStringKey, total: Int, days: Int, unit: String) -> some View {
        let value = days == 0 ? 0 : total / days
        return LabeledContent(title) { Text(days == 0 ? "–" : "\(value.formatted()) \(unit)").rolls(value) }
    }
}
