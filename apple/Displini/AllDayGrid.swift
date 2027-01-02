import DispliniKit
import SwiftData
import SwiftUI

extension EnvironmentValues {
    /// Whether all-day things are only small icons, which stay in view when the day is scrolled.
    @Entry var isSmallTile = false
}

/// Everything without a time: today's goals, trackers, calendar events and tasks, as round icons with a name below.
struct AllDayGrid: View {
    @Environment(\.dynamicTypeSize) private var size
    @AppStorage(Setting.showsWater) private var showsWater = false
    @AppStorage(Setting.showsFood) private var showsFood = false
    @AppStorage(Setting.showsSteps) private var showsSteps = false
    @AppStorage(Setting.showsWeather) private var showsWeather = false
    @Environment(DaySelection.self) private var selection
    let day: DayKey
    let tasks: [PlannerTask]
    let events: [CalendarEntry]
    let items: [TrackerItem]
    @Binding var editor: EditorRequest?
    /// One row of small icons, for the top of a day that is scrolled down.
    var isSmall = false

    private var isEmpty: Bool {
        !showsFood && hasNoTiles
    }

    /// Food has a line of its own below the icons.
    private var hasNoTiles: Bool {
        !showsWater && !showsSteps && tasks.isEmpty && events.isEmpty && items.isEmpty
    }

    /// Only today has a "now".
    private var weather: WeatherReport? { showsWeather && day == selection.today ? WeatherStore.shared.report : nil }

    var body: some View {
        if isEmpty && weather == nil {
            EmptyView()
        } else if isSmall {
            VStack(spacing: 0) {
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        if let weather { WeatherIcon(report: weather).frame(minWidth: 44, minHeight: 44) }
                        tiles
                    }
                    .padding(.horizontal, 12)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .environment(\.isSmallTile, true)
                Divider()
            }
            .background(Color("Page"))
            // VoiceOver already has the large ones.
            .accessibilityHidden(true)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if let weather {
                    WeatherIcon(report: weather).font(.subheadline.weight(.semibold)).foregroundStyle(Color.muted)
                }
                if !hasNoTiles {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 150 : 68), spacing: 8, alignment: .top)],
                        alignment: .leading, spacing: 12
                    ) { tiles }
                    // The icons speak for themselves on screen, but VoiceOver still says what they are.
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("All day")
                }
                if showsFood { FoodLine(day: day).padding(.top, 4) }
            }
            .padding(.bottom, 20)
        }
    }

    @ViewBuilder
    private var tiles: some View {
        GoalTiles(day: day, showsWater: showsWater, showsFood: showsFood && isSmall, showsSteps: showsSteps)
        ForEach(sortedEvents) { EventTile(event: $0) }
        ForEach(items) { TrackerTile(item: $0, day: day) }
        ForEach(tasks) { TaskTile(task: $0, day: day, editor: $editor) }
    }

    /// Birthdays and holidays come first.
    private var sortedEvents: [CalendarEntry] {
        events.filter { $0.special != nil } + events.filter { $0.special == nil }
    }
}

/// The measures that all tiles share.
private enum Tile {
    static let icon = 52.0
    static let smallIcon = 32.0

    static func size(isSmall: Bool) -> Double { isSmall ? smallIcon : icon }
}

private extension View {
    /// Leaves room for a finger around a small icon.
    func tileTapArea(isSmall: Bool) -> some View {
        frame(minWidth: isSmall ? 44 : nil, minHeight: isSmall ? 44 : nil).contentShape(.rect)
    }
}

private struct TileName: View {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.isSmallTile) private var isSmall
    let title: Text
    var detail: Text?
    var isDone = false

    var body: some View {
        if !isSmall { name }
    }

    private var name: some View {
        VStack(spacing: 0) {
            title
                .font(.caption.weight(.medium))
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
    @Environment(\.isSmallTile) private var isSmall
    let emoji: String
    let isDone: Bool

    var body: some View {
        Text(emoji)
            .font(isSmall ? .body : .title)
            .dynamicTypeSize(.large)
            .modifier(TileSurface(isDone: isDone))
    }
}

/// The white circle of an icon, with a check mark when it is done.
private struct TileSurface: ViewModifier {
    @Environment(\.isSmallTile) private var isSmall
    let isDone: Bool

    func body(content: Content) -> some View {
        content
            .frame(width: Tile.size(isSmall: isSmall), height: Tile.size(isSmall: isSmall))
            .opacity(isDone ? 0.45 : 1)
            .background { SoftSurface(shape: .circle) }
            .overlay(alignment: .bottomTrailing) {
                if isDone {
                    CheckMark(isDone: true)
                        .dynamicTypeSize(.large)
                        .scaleEffect(isSmall ? 0.7 : 1, anchor: .bottomTrailing)
                        .background(Color("Page"), in: Circle().scale(isSmall ? 0.7 : 1, anchor: .bottomTrailing))
                        .offset(x: 4, y: 4)
                }
            }
            .tileTapArea(isSmall: isSmall)
    }
}

private struct TaskTile: View {
    @Environment(\.modelContext) private var context
    let task: PlannerTask
    let day: DayKey
    @Binding var editor: EditorRequest?
    @Query private var photos: [TaskPhoto]
    @State private var confirmsDelete = false
    @State private var isOpen = false
    /// Set when the window closes to make place for the editor.
    @State private var editsNext = false

    init(task: PlannerTask, day: DayKey, editor: Binding<EditorRequest?>) {
        self.task = task
        self.day = day
        _editor = editor
        _photos = Query(TaskPhoto.of(task.id))
    }

    private var isDone: Bool { task.isCompleted(on: day) }

    /// Whether there is more to it than its name. Then a tap opens it instead of ticking it off.
    private var hasDetails: Bool { !task.checklist.isEmpty || !photos.isEmpty || task.place != nil }

    var body: some View {
        Group {
            if hasDetails {
                Button {
                    Haptics.play(.tap)
                    isOpen = true
                } label: {
                    VStack(spacing: 4) {
                        icon
                        TileName(title: Text(task.title), detail: detail, isDone: isDone)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.press)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Open \(task.title)")
                .accessibilityValue(spokenDetail)
                .accessibilityAction { isOpen = true }
                .accessibilityAction(named: isDone ? "Mark as Not Done" : "Mark as Done", toggle)
            } else {
                VStack(spacing: 4) {
                    Button(action: toggle) { icon }
                        .buttonStyle(.press)
                        .accessibilityLabel(isDone ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
                        .accessibilityValue(task.isImportant ? Text("Important") : Text(verbatim: ""))

                    Button(action: edit) {
                        TileName(title: Text(task.title), isDone: isDone).contentShape(.rect)
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel("Edit \(task.title)")
                }
            }
        }
        .sheet(isPresented: $isOpen, onDismiss: {
            guard editsNext else { return }
            editsNext = false
            edit()
        }) {
            TaskWindow(task: task, day: day) { editsNext = true }.leavesCard()
        }
        .contextMenu {
            Button("Edit", systemImage: "pencil", action: edit)
            Button("Delete", systemImage: "trash", role: .destructive) {
                if task.repeatRule == nil { withAnimation(.feedback) { context.remove(task) } } else { confirmsDelete = true }
            }
        }
        .deleteDialog(for: task, on: day, isPresented: $confirmsDelete)
    }

    private var icon: some View {
        TileIcon(emoji: task.emoji, isDone: isDone)
            .overlay(alignment: .topLeading) { if task.isImportant { PriorityFlag().offset(x: -4, y: -4) } }
    }

    private var checked: Int { task.checklist.filter { task.isChecked($0, on: day) }.count }

    /// A small symbol for each thing that the window shows.
    private var detail: Text {
        var parts: [Text] = []
        if !task.checklist.isEmpty {
            parts.append(Text("\(Image(systemName: "checklist")) \(checked)/\(task.checklist.count)"))
        }
        if !photos.isEmpty { parts.append(Text("\(Image(systemName: "photo"))")) }
        if task.place != nil { parts.append(Text("\(Image(systemName: "mappin.and.ellipse"))")) }
        return parts.dropFirst().reduce(parts.first ?? Text(verbatim: "")) { Text("\($0)  \($1)") }
    }

    private var spokenDetail: String {
        var parts: [String] = []
        if isDone { parts.append(String(localized: "Done")) }
        if task.isImportant { parts.append(String(localized: "Important")) }
        if !task.checklist.isEmpty { parts.append(String(localized: "\(checked) of \(task.checklist.count)")) }
        if !photos.isEmpty {
            parts.append(photos.count == 1 ? String(localized: "1 photo") : String(localized: "\(photos.count) photos"))
        }
        if let place = task.place { parts.append(place.name) }
        return parts.joined(separator: ", ")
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
                TileIcon(emoji: item.emoji, isDone: isDone)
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
        .sheet(isPresented: $opensFeature) { FeatureSheet(feature: item.feature).leavesCard() }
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
    @Environment(\.isSmallTile) private var isSmall
    @Environment(CalendarStore.self) private var store
    let event: CalendarEntry

    private var isDone: Bool { store.isDone(event) }

    var body: some View {
        if event.isCheckable {
            Button { store.toggle(event) } label: { tile.contentShape(.rect) }
                .buttonStyle(.press)
                .accessibilityLabel(isDone ? "Mark \(event.title) as not done" : "Mark \(event.title) as done")
                .accessibilityValue(event.calendarName)
                .canLeaveToDo(event)
        } else {
            tile
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(event.title)
                .accessibilityValue(event.calendarName)
                .canLeaveToDo(event)
        }
    }

    private var tile: some View {
        VStack(spacing: 4) {
            EventIcon(event: event, emojiFont: isSmall ? .body : .title, symbolFont: isSmall ? .footnote : .title3)
                .dynamicTypeSize(.large)
                .modifier(TileSurface(isDone: isDone))
            TileName(title: Text(event.title), detail: Text(event.calendarName), isDone: isDone)
        }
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
    @Environment(\.isSmallTile) private var isSmall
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
                    .font(isSmall ? .footnote : .title3)
                    .dynamicTypeSize(.large)
                    .foregroundStyle(Color.brandText)
                    .symbolEffect(.bounce, value: reduceMotion ? 0 : value)
                    .frame(width: Tile.size(isSmall: isSmall), height: Tile.size(isSmall: isSmall))
                    .background { ProgressRing(fraction: isShown ? fraction : 0, width: isSmall ? 3 : 4) }
                    .background { SoftSurface(shape: .circle) }
                    .tileTapArea(isSmall: isSmall)
                TileName(
                    title: Text(feature.title),
                    detail: Text("\(value) \(unit)")
                )
                .rolls(value)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.press)
        .animation(.filling, value: isShown)
        .animation(.filling, value: value)
        .onAppear { isShown = true }
        .accessibilityLabel(Text(feature.title))
        .accessibilityValue("\(value) of \(goal) \(unit)")
        .sheet(isPresented: $isOpen) { FeatureSheet(feature: feature).leavesCard().presentationDetents([.medium, .large]) }
    }
}
