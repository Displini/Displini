import DispliniKit
import SwiftData
import SwiftUI

extension EnvironmentValues {
    /// Whether habits are only small icons, which stay in view when the day is scrolled.
    @Entry var isSmallTile = false
}

/// Something without a time that only tells something, so there is nothing to tick off.
enum Announcement: Identifiable {
    /// A birthday or holiday.
    case event(CalendarEntry)
    /// From a tracker, such as a payday.
    case notice(TrackerItem)

    @MainActor static func all(events: [CalendarEntry], items: [TrackerItem]) -> [Announcement] {
        events.filter { $0.isAllDay && !$0.isCheckable }.map(Announcement.event)
            + items.filter { $0.start == nil && !$0.isCheckable }.map(Announcement.notice)
    }

    var id: String {
        switch self {
        case .event(let event): event.id
        case .notice(let item): item.id
        }
    }

    var emoji: String {
        switch self {
        case .event(let event): event.emoji ?? ""
        case .notice(let item): item.emoji
        }
    }
}

/// Everything without a time. Each kind has a place and a look of its own: announcements are plain text, habits have a
/// ring that fills up, and tasks have a check circle, like those on the timeline.
struct AllDayGrid: View {
    @Environment(\.dynamicTypeSize) private var size
    @AppStorage(Setting.showsWater) private var showsWater = false
    @AppStorage(Setting.showsFood) private var showsFood = false
    @AppStorage(Setting.showsSteps) private var showsSteps = false
    @AppStorage(Setting.showsWeather) private var showsWeather = false
    @Environment(DaySelection.self) private var selection
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    let day: DayKey
    let tasks: [PlannerTask]
    let events: [CalendarEntry]
    let items: [TrackerItem]
    @Binding var editor: EditorRequest?
    /// One row of small icons, for the top of a day that is scrolled down.
    var isSmall = false
    /// Scrolls back to the tasks, from the count in the small row.
    var onShowTasks: () -> Void = {}

    private var announcements: [Announcement] { Announcement.all(events: events, items: items) }

    private var shownHabits: [Habit] { habits.filter { $0.plannerLog(today: selection.today).isShown(on: day) } }

    private var rows: [AnytimeRow] {
        items.filter(\.isCheckable).map(AnytimeRow.tracker) + tasks.map(AnytimeRow.task)
            + events.filter(\.isCheckable).map(AnytimeRow.event)
    }

    /// Nobody has to tick off a calendar event, so those don't count.
    private var states: [Bool] {
        items.filter(\.isCheckable).map { $0.isDone(on: day) } + tasks.map { $0.isCompleted(on: day) }
    }

    /// Only today has a "now".
    private var weather: WeatherReport? { showsWeather && day == selection.today ? WeatherStore.shared.report : nil }

    var body: some View {
        if isSmall { smallRow } else { page }
    }

    @ViewBuilder
    private var page: some View {
        let announcements = announcements, rows = rows, habits = shownHabits
        if weather != nil || !announcements.isEmpty || showsWater || showsSteps || showsFood || !rows.isEmpty
            || !habits.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                if weather != nil || !announcements.isEmpty {
                    AnnouncementLine(weather: weather, announcements: announcements)
                }
                if showsWater || showsFood || showsSteps || !habits.isEmpty {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 150 : 68), spacing: 8, alignment: .top)],
                        alignment: .leading, spacing: 12
                    ) {
                        GoalTiles(day: day, showsWater: showsWater, showsFood: showsFood, showsSteps: showsSteps)
                        ForEach(habits) { HabitTile(habit: $0, day: day) }
                    }
                    // The rings speak for themselves on screen, but VoiceOver still says what they are.
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Habits")
                }
                if !rows.isEmpty { AnytimeCard(rows: rows, day: day, editor: $editor) }
            }
            .padding(.bottom, 20)
        }
    }

    /// The announcements are next to the weekday then, see `DayTitle`.
    private var smallRow: some View {
        VStack(spacing: 0) {
            let habits = shownHabits
            let hasHabits = showsWater || showsFood || showsSteps || !habits.isEmpty
            let states = states
            if hasHabits || !states.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        GoalTiles(day: day, showsWater: showsWater, showsFood: showsFood, showsSteps: showsSteps)
                        ForEach(habits) { HabitTile(habit: $0, day: day) }
                        if hasHabits, !states.isEmpty {
                            Divider().frame(height: 24).padding(.horizontal, 8)
                        }
                        if !states.isEmpty {
                            OpenCount(open: states.filter { !$0 }.count, action: onShowTasks)
                        }
                    }
                    .padding(.horizontal, 12)
                    // Room for the shadows.
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .environment(\.isSmallTile, true)
            }
            Divider()
        }
        .background(Color("Page"))
        // VoiceOver already has the large ones.
        .accessibilityHidden(true)
    }
}

/// How many tasks without a time are left.
private struct OpenCount: View {
    let open: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                CheckMark(isDone: open == 0).imageScale(.small)
                Text(open == 0 ? "All done" : "\(open) to do")
                    .font(.footnote.weight(.semibold))
                    .rolls(open)
            }
            .dynamicTypeSize(.large)
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .frame(height: 32)
            .background { SoftSurface(shape: .rect(cornerRadius: 12, style: .continuous)) }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.press)
        .animation(.feedback, value: open)
    }
}

// MARK: Announcements

/// The weather, birthdays and holidays as plain text, because there is nothing to do about them.
private struct AnnouncementLine: View {
    let weather: WeatherReport?
    let announcements: [Announcement]

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let weather { WeatherIcon(report: weather).frame(minHeight: 28) }
            if weather != nil, !announcements.isEmpty { Divider().frame(height: 16).padding(.vertical, 6) }
            VStack(alignment: .leading, spacing: 4) {
                ForEach(announcements) { AnnouncementText(announcement: $0) }
            }
        }
        .padding(.horizontal, 4)
    }
}

private struct AnnouncementText: View {
    let announcement: Announcement
    @State private var opensFeature = false

    var body: some View {
        switch announcement {
        case .event(let event):
            line(event.title)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(event.title)
                .accessibilityValue(event.calendarName)
                .canLeaveToDo(event)
        case .notice(let item):
            Button { opensFeature = true } label: {
                line(item.title, detail: item.detail).padding(.vertical, 8).contentShape(.rect)
            }
            .buttonStyle(.press)
            // Easy to hit, without making the line higher.
            .padding(.vertical, -8)
            .accessibilityLabel(item.title)
            .accessibilityValue(item.detail)
            .accessibilityHint(Text("Opens \(Text(item.feature.title))"))
            .sheet(isPresented: $opensFeature) { FeatureSheet(feature: item.feature).leavesCard() }
        }
    }

    private func line(_ title: String, detail: String = "") -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(announcement.emoji).accessibilityHidden(true)
            Text(title).fontWeight(.medium)
            if !detail.isEmpty { Text(detail).foregroundStyle(Color.muted) }
        }
        .font(.subheadline)
        .multilineTextAlignment(.leading)
        .frame(minHeight: 28)
        .contentShape(.rect)
    }
}

// MARK: Tasks without a time

private enum AnytimeRow: Identifiable {
    case tracker(TrackerItem)
    case task(PlannerTask)
    case event(CalendarEntry)

    var id: String {
        switch self {
        case .tracker(let item): item.id
        case .task(let task): task.id.uuidString
        case .event(let event): event.id
        }
    }
}

/// What has to be done today at any time, in one card.
private struct AnytimeCard: View {
    @Environment(\.dynamicTypeSize) private var size
    let rows: [AnytimeRow]
    let day: DayKey
    @Binding var editor: EditorRequest?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                if row.id != rows.first?.id {
                    Divider().padding(.leading, size.isAccessibilitySize ? 12 : 12 + CardLayout.titleLeading)
                }
                switch row {
                case .tracker(let item):
                    TrackerRow(item: item, day: day)
                        .padding(.horizontal, 12)
                        .contentShape(.rect)
                        .swipesToOpen(item)
                        // A row that is swiped stays inside the card that it shares.
                        .environment(\.isSideBySide, true)
                case .task(let task):
                    AnytimeTask(task: task, day: day, editor: $editor)
                case .event(let event):
                    AnytimeEvent(event: event)
                }
            }
        }
        .cardBackground()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("All day")
    }
}

private struct AnytimeTask: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var size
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

    /// Whether there is more to it than its name. Then a tap opens it, and only the circle ticks it off.
    private var hasDetails: Bool { !task.checklist.isEmpty || !photos.isEmpty || task.place != nil }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Button(action: open) {
                CardLine(isDone: hasDetails ? nil : isDone) {
                    // Without it, a title in large text has room for its words.
                    if !size.isAccessibilitySize {
                        EmojiBadge(
                            emoji: task.emoji, color: Color(hex: task.colorHex), isDone: isDone, isFlagged: task.isImportant
                        )
                    }
                } details: {
                    details
                }
                .padding(.vertical, 4)
                .contentShape(.rect)
            }
            .buttonStyle(.pressCard)
            .accessibilityLabel(hasDetails ? "Open \(task.title)" : isDone ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
            .accessibilityValue(spokenDetail)
            .accessibilityAction(named: "Edit", edit)
            .accessibilityAction(named: "Delete", delete)
            if hasDetails {
                Button(action: toggle) {
                    CheckMark(isDone: isDone)
                        .frame(width: 34, height: CardLayout.badge, alignment: .trailing)
                        .padding(.trailing, 10)
                        .contentShape(.rect)
                }
                .buttonStyle(.press)
                .padding(.vertical, 4)
                // In line with the circles of the other rows.
                .padding(.trailing, -10)
                .accessibilityLabel(isDone ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
            }
        }
        .padding(.horizontal, 12)
        .contentShape(.rect)
        .contextMenu {
            Button("Edit", systemImage: "pencil", action: edit)
            Button("Delete", systemImage: "trash", role: .destructive, action: delete)
        }
        .swipesToEdit(task, isOn: true, onEdit: edit, onDelete: delete)
        // A row that is swiped stays inside the card that it shares.
        .environment(\.isSideBySide, true)
        .sheet(isPresented: $isOpen, onDismiss: {
            guard editsNext else { return }
            editsNext = false
            edit()
        }) {
            TaskWindow(task: task, day: day) { editsNext = true }.leavesCard()
        }
        .deleteDialog(for: task, on: day, isPresented: $confirmsDelete)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(task.title)
                .font(.headline)
                .foregroundStyle(isDone ? Color.muted : .primary)
                .fixedSize(horizontal: false, vertical: true)
            if hasDetails || task.isImportant && size.isAccessibilitySize {
                detail.font(.footnote).foregroundStyle(Color.muted)
            }
        }
        .multilineTextAlignment(.leading)
        // A title alone stands in the middle of its icon.
        .frame(minHeight: CardLayout.badge)
    }

    private var checked: Int { task.checklist.filter { task.isChecked($0, on: day) }.count }

    /// A small symbol for each thing that the window shows.
    private var detail: Text {
        var parts: [Text] = []
        // On its icon, unless large text has no room for that.
        if task.isImportant, size.isAccessibilitySize {
            parts.append(Text("\(Image(systemName: "flag.fill"))").foregroundStyle(.red))
        }
        if !task.checklist.isEmpty {
            parts.append(Text("\(Image(systemName: "checklist")) \(checked)/\(task.checklist.count)"))
        }
        if !photos.isEmpty { parts.append(Text("\(Image(systemName: "photo")) \(photos.count)")) }
        if let place = task.place { parts.append(Text("\(Image(systemName: "mappin.and.ellipse")) \(place.name)")) }
        return parts.dropFirst().reduce(parts.first ?? Text(verbatim: "")) { Text("\($0)  \($1)") }
    }

    private var spokenDetail: String {
        var parts: [String] = []
        if isDone, hasDetails { parts.append(String(localized: "Done")) }
        if task.isImportant { parts.append(String(localized: "Important")) }
        if !task.checklist.isEmpty { parts.append(String(localized: "\(checked) of \(task.checklist.count)")) }
        if !photos.isEmpty {
            parts.append(photos.count == 1 ? String(localized: "1 photo") : String(localized: "\(photos.count) photos"))
        }
        if let place = task.place { parts.append(place.name) }
        return parts.joined(separator: ", ")
    }

    private func open() {
        guard hasDetails else { return toggle() }
        Haptics.play(.tap)
        isOpen = true
    }

    private func edit() { editor = .edit(task, day: day) }

    private func delete() {
        if task.repeatRule == nil { withAnimation(.feedback) { context.remove(task) } } else { confirmsDelete = true }
    }

    private func toggle() {
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.feedback) { task.setCompleted(!isDone, on: day) }
        context.saveNow()
    }
}

/// An event for the whole day. Tapping it ticks it off in Displini only.
private struct AnytimeEvent: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size
    let event: CalendarEntry

    private var isDone: Bool { store.isDone(event) }

    var body: some View {
        Button { store.toggle(event) } label: {
            CardLine(isDone: isDone) {
                if !size.isAccessibilitySize { EventBadge(event: event, isDone: isDone) }
            } details: {
                EventText(event: event, isDone: isDone).frame(minHeight: CardLayout.badge)
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.pressCard)
        .padding(.horizontal, 12)
        .accessibilityLabel(isDone ? "Mark \(event.title) as not done" : "Mark \(event.title) as done")
        .accessibilityValue(event.calendarName)
        .canLeaveToDo(event)
    }
}

// MARK: Habits

/// The measures that all rings share.
enum Tile {
    static let icon = 52.0
    static let smallIcon = 32.0

    static func size(isSmall: Bool) -> Double { isSmall ? smallIcon : icon }
}

struct TileName: View {
    @Environment(\.dynamicTypeSize) private var size
    let title: Text
    let detail: Text

    var body: some View {
        VStack(spacing: 0) {
            title.font(.caption.weight(.medium)).lineLimit(2)
            detail
                .font(.caption2).foregroundStyle(Color.muted)
                .lineLimit(size.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.85)
        }
        .multilineTextAlignment(.center)
        // A name of one line is still high enough to tap.
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .top)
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
    @State private var logsFood = false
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
                .contextMenu { Button("Log Food", systemImage: "plus") { logsFood = true } }
                .sheet(isPresented: $logsFood) {
                    FoodLogView(kind: .usual(at: TimeText.minute(of: Date())), day: day).leavesCard()
                }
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

    /// The whole circle has the colour once the goal is reached. Food has a limit, which is nothing to celebrate.
    private var isFull: Bool { isShown && fraction >= 1 && feature != .food }

    var body: some View {
        Button { isOpen = true } label: {
            VStack(spacing: 4) {
                Image(systemName: feature.symbol)
                    .font(isSmall ? .footnote : .title3)
                    .dynamicTypeSize(.large)
                    .foregroundStyle(isFull ? Color.onBrand : Color.brandText)
                    .symbolEffect(.bounce, value: reduceMotion ? 0 : value)
                    .frame(width: Tile.size(isSmall: isSmall), height: Tile.size(isSmall: isSmall))
                    .background { if isFull { Circle().fill(Color.brand).transition(.opacity) } }
                    .background { ProgressRing(fraction: isShown ? fraction : 0, width: isSmall ? 3 : 4) }
                    .background { SoftSurface(shape: .circle) }
                    // Leaves room for a finger around a small icon.
                    .frame(minWidth: isSmall ? 44 : nil, minHeight: isSmall ? 44 : nil)
                    .contentShape(.rect)
                if !isSmall {
                    TileName(title: Text(feature.title), detail: Text("\(value) \(unit)")).rolls(value)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.press)
        .animation(.filling, value: isShown)
        .animation(.filling, value: value)
        .onAppear { isShown = true }
        .accessibilityLabel(Text(feature.title))
        .accessibilityValue(goal > 0 ? Text("\(value) of \(goal) \(unit)") : Text("\(value) \(unit)"))
        .sheet(isPresented: $isOpen) {
            // The meals of a day need the whole screen.
            FeatureSheet(feature: feature).leavesCard().presentationDetents(feature == .food ? [.large] : [.medium, .large])
        }
    }
}
