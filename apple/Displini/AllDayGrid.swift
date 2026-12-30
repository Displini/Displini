import DispliniKit
import SwiftData
import SwiftUI

/// Everything without a time: today's goals, trackers, calendar events and tasks, as round icons with a name below.
struct AllDayGrid: View {
    @Environment(\.dynamicTypeSize) private var size
    @AppStorage(Setting.showsWater) private var showsWater = false
    @AppStorage(Setting.showsFood) private var showsFood = false
    @AppStorage(Setting.showsSteps) private var showsSteps = false
    let day: DayKey
    let tasks: [PlannerTask]
    let events: [CalendarEntry]
    let items: [TrackerItem]
    @Binding var editor: EditorRequest?

    var body: some View {
        if showsWater || showsFood || showsSteps || !tasks.isEmpty || !events.isEmpty || !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("All day").font(.subheadline.weight(.semibold)).foregroundStyle(Color.muted)
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 150 : 68), spacing: 8, alignment: .top)],
                    alignment: .leading, spacing: 12
                ) {
                    GoalTiles(day: day, showsWater: showsWater, showsFood: showsFood, showsSteps: showsSteps)
                    ForEach(sortedEvents) { EventTile(event: $0) }
                    ForEach(items) { TrackerTile(item: $0, day: day) }
                    ForEach(tasks) { TaskTile(task: $0, day: day, editor: $editor) }
                }
                Divider().padding(.top, 8)
            }
            .padding(.bottom, 16)
        }
    }

    /// Birthdays and holidays come first.
    private var sortedEvents: [CalendarEntry] {
        events.filter { $0.special != nil } + events.filter { $0.special == nil }
    }
}

/// The measures that all tiles share.
private enum Tile {
    static let icon = 52.0
}

private struct TileName: View {
    @Environment(\.dynamicTypeSize) private var size
    let title: Text
    var detail: Text?
    var isDone = false

    var body: some View {
        VStack(spacing: 0) {
            title
                .font(.caption.weight(.medium))
                .strikethrough(isDone)
                .foregroundStyle(isDone ? Color.muted : .primary)
                .lineLimit(2)
            if let detail {
                detail
                    .font(.caption2).foregroundStyle(Color.muted)
                    .lineLimit(size.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.85)
            }
        }
        .multilineTextAlignment(.center)
        // A name of one line is still high enough to tap.
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .top)
    }
}

/// The round icon of something that can be ticked off. The icon itself is the button.
private struct TileIcon: View {
    let emoji: String
    let color: Color
    let isDone: Bool

    var body: some View {
        Text(emoji)
            .font(.title)
            .dynamicTypeSize(.large)
            .frame(width: Tile.icon, height: Tile.icon)
            .background(color, in: .circle)
            .opacity(isDone ? 0.45 : 1)
            .overlay(alignment: .bottomTrailing) {
                if isDone {
                    CheckMark(isDone: true)
                        .dynamicTypeSize(.large)
                        .background(Color("Page"), in: .circle)
                        .offset(x: 4, y: 4)
                }
            }
            .contentShape(.circle)
    }
}

private struct TaskTile: View {
    @Environment(\.modelContext) private var context
    let task: PlannerTask
    let day: DayKey
    @Binding var editor: EditorRequest?
    @State private var confirmsDelete = false

    private var isDone: Bool { task.isCompleted(on: day) }

    var body: some View {
        VStack(spacing: 4) {
            Button(action: toggle) {
                TileIcon(emoji: task.emoji, color: Color(hex: task.colorHex), isDone: isDone)
                    .overlay(alignment: .topLeading) { if task.isImportant { PriorityFlag().offset(x: -4, y: -4) } }
            }
            .buttonStyle(.press)
            .accessibilityLabel(isDone ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
            .accessibilityValue(task.isImportant ? Text("Important") : Text(verbatim: ""))

            Button(action: edit) {
                TileName(title: Text(task.title), detail: progress, isDone: isDone).contentShape(.rect)
            }
            .buttonStyle(.press)
            .accessibilityLabel("Edit \(task.title)")
        }
        .contextMenu {
            Button("Edit", systemImage: "pencil", action: edit)
            Button("Delete", systemImage: "trash", role: .destructive) {
                if task.repeatRule == nil { withAnimation(.feedback) { context.remove(task) } } else { confirmsDelete = true }
            }
        }
        .deleteDialog(for: task, on: day, isPresented: $confirmsDelete)
    }

    private var progress: Text? {
        guard !task.checklist.isEmpty else { return nil }
        let checked = task.checklist.filter { task.isChecked($0, on: day) }.count
        return Text("\(checked) of \(task.checklist.count)")
    }

    private func edit() { editor = .edit(task, day: day) }

    private func toggle() {
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.feedback) { task.setCompleted(!isDone, on: day) }
        context.saveNow()
    }
}

private struct TrackerTile: View {
    @Environment(\.modelContext) private var context
    let item: TrackerItem
    let day: DayKey
    @State private var opensFeature = false

    private var isDone: Bool { item.isDone(on: day) }

    var body: some View {
        VStack(spacing: 4) {
            Button {
                if item.isCheckable { toggle() } else { opensFeature = true }
            } label: {
                TileIcon(emoji: item.emoji, color: Color(hex: item.colorHex), isDone: isDone)
            }
            .buttonStyle(.press)
            .accessibilityLabel(label)

            Button { opensFeature = true } label: {
                TileName(
                    title: Text(item.title), detail: item.detail.isEmpty ? nil : Text(item.detail), isDone: isDone
                )
                .contentShape(.rect)
            }
            .buttonStyle(.press)
            .accessibilityLabel(Text("Open \(Text(item.feature.title))"))
        }
        .sheet(isPresented: $opensFeature) { FeatureSheet(feature: item.feature) }
    }

    private var label: Text {
        guard item.isCheckable else { return Text(item.title) }
        return isDone ? Text("Mark \(item.title) as not done") : Text("Mark \(item.title) as done")
    }

    private func toggle() {
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.feedback) { item.setDone(!isDone, on: day) }
        context.saveNow()
    }
}

private struct EventTile: View {
    let event: CalendarEntry

    var body: some View {
        VStack(spacing: 4) {
            EventIcon(event: event, emojiFont: .title, symbolFont: .title3)
                .dynamicTypeSize(.large)
                .frame(width: Tile.icon, height: Tile.icon)
                .background(event.color.opacity(0.18), in: .circle)
            TileName(title: Text(event.title), detail: Text(event.calendarName))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(event.title)
        .accessibilityValue(event.calendarName)
        .canLeaveToDo(event)
    }
}

/// Water, food and steps. The ring shows how far the goal is, and a tap opens the tracker to fill in more.
private struct GoalTiles: View {
    @Environment(\.modelContext) private var context
    @Query private var drinks: [WaterDrink]
    @Query private var meals: [Meal]
    @Query private var stepDays: [StepDay]
    @AppStorage(Setting.waterGoalMl) private var waterGoalMl = 2000
    @AppStorage(Setting.waterUnit) private var waterUnit = WaterUnit.ml
    @AppStorage(Setting.calorieGoal) private var calorieGoal = 2000
    @AppStorage(Setting.stepGoal) private var stepGoal = 10_000
    private let day: DayKey
    private let showsWater: Bool, showsFood: Bool, showsSteps: Bool

    init(day: DayKey, showsWater: Bool, showsFood: Bool, showsSteps: Bool) {
        (self.day, self.showsWater, self.showsFood, self.showsSteps) = (day, showsWater, showsFood, showsSteps)
        let key = day.string
        _drinks = Query(filter: #Predicate<WaterDrink> { $0.dayString == key })
        _meals = Query(filter: #Predicate<Meal> { $0.dayString == key })
        _stepDays = Query(filter: #Predicate<StepDay> { $0.dayString == key })
    }

    var body: some View {
        if showsWater {
            GoalTile(
                feature: .water, value: waterUnit.amount(fromMl: drinks.reduce(0) { $0 + $1.ml }),
                goal: waterUnit.amount(fromMl: waterGoalMl), unit: waterUnit.rawValue
            )
            .contextMenu {
                ForEach(waterUnit.quickAmounts, id: \.self) { amount in
                    Button("Add \(amount) \(waterUnit.rawValue)", systemImage: "plus") {
                        context.logWater(ml: waterUnit.ml(from: amount), on: day)
                    }
                }
            }
        }
        if showsFood {
            GoalTile(feature: .food, value: meals.reduce(0) { $0 + $1.calories }, goal: calorieGoal, unit: "kcal")
        }
        if showsSteps {
            GoalTile(
                feature: .steps, value: stepDays.map(\.total).max() ?? 0, goal: stepGoal, unit: String(localized: "steps")
            )
        }
    }
}

private struct GoalTile: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let feature: Feature
    let value: Int
    let goal: Int
    let unit: String
    @State private var isOpen = false
    @State private var isShown = false

    private var fraction: Double { goal > 0 ? min(1, max(0, Double(value) / Double(goal))) : 0 }

    var body: some View {
        Button { isOpen = true } label: {
            VStack(spacing: 4) {
                Image(systemName: feature.symbol)
                    .font(.title3)
                    .dynamicTypeSize(.large)
                    .foregroundStyle(Color.brandText)
                    .symbolEffect(.bounce, value: reduceMotion ? 0 : value)
                    .frame(width: Tile.icon, height: Tile.icon)
                    .background { ProgressRing(fraction: isShown ? fraction : 0, width: 4) }
                TileName(
                    title: Text(feature.title),
                    detail: Text("\(value) \(unit)")
                )
                .contentTransition(.numericText())
            }
            .contentShape(.rect)
        }
        .buttonStyle(.press)
        .animation(.filling, value: isShown)
        .animation(.filling, value: value)
        .onAppear { isShown = true }
        .accessibilityLabel(Text(feature.title))
        .accessibilityValue("\(value) of \(goal) \(unit)")
        .sheet(isPresented: $isOpen) { FeatureSheet(feature: feature).presentationDetents([.medium, .large]) }
    }
}
