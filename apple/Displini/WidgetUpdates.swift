import DispliniKit
import SwiftData
import SwiftUI
#if os(iOS)
import WidgetKit
#endif

/// Keeps the widgets in step with the planner.
///
/// Widgets can't open the task database. They read a summary that `write` makes, and leave what someone ticks off
/// for `carryOutChanges`.
@MainActor
enum WidgetUpdates {
    /// Someone who doesn't open the app for longer sees an empty widget.
    private static let daysAhead = 7
    /// More than fit in the largest widget, because ticked off ones make room.
    private static let mostReminders = 20
    private static let calendar = CalendarStore()

    /// `ModelContext.saveNow` calls it. Call it yourself after changes that arrive in another way.
    static func write(from context: ModelContext) {
        #if os(iOS)
        guard let store = WidgetStore.shared else { return }
        do {
            if try store.write(summary(from: context)) { WidgetCenter.shared.reloadAllTimelines() }
        } catch {
            assertionFailure("Could not write the widget summary: \(error)")
        }
        #endif
    }

    /// Carries out what was done in a widget while the app was closed.
    static func carryOutChanges(in context: ModelContext) {
        guard let store = WidgetStore.shared else { return }
        for change in store.changes() {
            switch change.action {
            case .setDone(let done, let entryID, let day):
                // Something that was deleted in the meantime is skipped.
                if let day = DayKey(day) { context.setDone(done, itemID: entryID, on: day) }
            case .drink(let ml, let day):
                guard let day = DayKey(day), ml > 0 else { break }
                let id = change.id
                // It is already there if the app stopped before the change was removed.
                let known = try? context.fetchCount(FetchDescriptor<WaterDrink>(predicate: #Predicate { $0.id == id }))
                if known == 0 {
                    let drink = WaterDrink(ml: ml, day: day)
                    drink.id = id
                    context.insert(drink)
                    context.saveNow()
                }
            }
            // An unsaved change would be lost with its file. The next time tries again.
            if !context.hasChanges { store.remove(change) }
        }
    }

    /// After everything was deleted.
    static func clear() {
        WidgetStore.shared?.removeEverything()
        #if os(iOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    #if os(iOS)
    private static func summary(from context: ModelContext) -> WidgetSummary {
        let today = DayKey(Date())
        let days = (0..<daysAhead).map { today.adding(days: $0) }
        let settings = UserDefaults.standard
        let allTasks = (try? context.fetch(FetchDescriptor<PlannerTask>())) ?? []
        let tasks = TaskIndex(allTasks)
        // The Calendar tab can leave out all tasks, or those of a calendar that is off.
        let hidden = Set(((try? context.fetch(FetchDescriptor<TaskCalendar>())) ?? []).filter(\.isHidden).map(\.id))
        let calendarTasks = TaskIndex(
            settings.bool(forKey: Setting.showsTasksInCalendar)
                ? allTasks.filter { $0.calendarID.map { !hidden.contains($0) } ?? true } : []
        )
        let trackers = TrackerData(context: context)
        calendar.refresh()
        let months = months(from: today)
        let events = calendar.entries(on: months)
        return WidgetSummary(
            days: days.map { day in
                // Anyone can see a home screen, so medication and the cycle only show in widgets of their own.
                let items = trackers.items(on: day)
                let doses = items.filter { $0.feature == .medication && $0.isCheckable }
                let shown = items.filter { $0.feature != .medication && $0.feature != .cycle }
                let dayEvents = events[day] ?? []
                return WidgetDay(
                    day: day.string,
                    entries: tasks.on(day).map { WidgetEntry($0, on: day) } + shown.map { WidgetEntry($0, on: day) }
                        + dayEvents.filter { calendar.isOnToDo($0) }.map(WidgetEntry.init),
                    doses: doses.map { WidgetEntry($0, on: day) },
                    calendar: calendarTasks.on(day).map { WidgetEntry($0, on: day) } + dayEvents.map(WidgetEntry.init),
                    prompt: DailyText.prompt(on: day)
                )
            },
            reminders: reminders(allTasks, today: today),
            busyDays: months.filter { events[$0] != nil || !calendarTasks.on($0).isEmpty }.map(\.string),
            firstWeekday: settings.integer(forKey: Setting.firstWeekday),
            water: water(on: today, in: context),
            food: food(on: today, in: context),
            cycle: trackers.cycle.situation.hasEstimates ? cycle(trackers.periodDays) : nil,
            journalDay: journalDay(in: context),
            colors: WidgetColors(light: shade(.light), dark: shade(.dark))
        )
    }

    /// This month and the next, because a month can end while the app is closed.
    private static func months(from today: DayKey) -> [DayKey] {
        let first = DayKey(year: today.year, month: today.month, day: 1)
        let end = first.adding(months: 2)
        return (0..<(end.ordinal - first.ordinal)).map { first.adding(days: $0) }
    }

    /// The same as under "To schedule" on the Reminders tab, without those from the Reminders app.
    private static func reminders(_ tasks: [PlannerTask], today: DayKey) -> [WidgetEntry] {
        let open = tasks
            .filter { $0.repeatRule == nil && $0.completedAt == nil }
            .sorted { $0.createdAt > $1.createdAt }
        let missed = open
            .filter { $0.day != nil && $0.dayString < today.string }
            .sorted { $0.dayString > $1.dayString }
        return (open.filter { $0.day == nil } + missed).prefix(mostReminders).map { task in
            var entry = WidgetEntry(task, on: today)
            entry.start = nil
            entry.missedDay = task.day?.string
            return entry
        }
    }

    private static func food(on day: DayKey, in context: ModelContext) -> WidgetFood {
        let settings = UserDefaults.standard
        let key = day.string
        let meals = (try? context.fetch(FetchDescriptor<Meal>(predicate: #Predicate { $0.dayString == key }))) ?? []
        return WidgetFood(
            day: key,
            calories: meals.reduce(0) { $0 + $1.calories }, calorieGoal: settings.integer(forKey: Setting.calorieGoal),
            protein: meals.reduce(0) { $0 + $1.protein }, proteinGoal: settings.integer(forKey: Setting.proteinGoal)
        )
    }

    private static func cycle(_ periodDays: [DayKey]) -> WidgetCycle? {
        let forecast = CycleForecast(periodDays: periodDays)
        guard let last = forecast.periods.last?.start, let next = forecast.nextStart else { return nil }
        return WidgetCycle(lastStart: last.string, nextStart: next.string)
    }

    private static func journalDay(in context: ModelContext) -> String {
        var newest = FetchDescriptor<JournalEntry>(sortBy: [SortDescriptor(\.dayString, order: .reverse)])
        newest.fetchLimit = 1
        return (try? context.fetch(newest).first?.dayString) ?? ""
    }

    private static func water(on day: DayKey, in context: ModelContext) -> WidgetWater {
        let settings = UserDefaults.standard
        let key = day.string
        let drinks = (try? context.fetch(FetchDescriptor<WaterDrink>(predicate: #Predicate { $0.dayString == key }))) ?? []
        return WidgetWater(
            day: key, ml: drinks.reduce(0) { $0 + $1.ml }, goalMl: settings.integer(forKey: Setting.waterGoalMl),
            unit: WaterUnit(rawValue: settings.string(forKey: Setting.waterUnit) ?? "") ?? .ml
        )
    }

    private static func shade(_ style: UIUserInterfaceStyle) -> WidgetColors.Shade {
        let traits = UITraitCollection(userInterfaceStyle: style)
        func hex(_ color: Color) -> String { Color(uiColor: UIColor(color).resolvedColor(with: traits)).hex }
        return WidgetColors.Shade(fill: hex(.brand), onFill: hex(.onBrand))
    }
    #endif
}

#if os(iOS)
@MainActor
private extension WidgetEntry {
    init(_ task: PlannerTask, on day: DayKey) {
        self.init(
            id: task.id.uuidString, title: task.title, emoji: task.emoji, colorHex: task.colorHex,
            start: task.startMinute, duration: task.durationMinutes,
            isCheckable: true, isDone: task.isCompleted(on: day)
        )
    }

    init(_ item: TrackerItem, on day: DayKey) {
        self.init(
            id: item.id, title: item.title, emoji: item.emoji, colorHex: item.colorHex,
            start: item.start, duration: item.duration,
            isCheckable: item.isCheckable, isDone: item.isDone(on: day)
        )
    }

    init(_ event: CalendarEntry) {
        self.init(
            id: event.id, title: event.title, emoji: event.emoji ?? "", colorHex: event.color.hex,
            start: event.isAllDay ? nil : event.start, duration: event.end - event.start,
            isCheckable: false, isDone: false
        )
    }
}

private extension Color {
    /// Six hexadecimal digits, for a colour that is the same by day and at night.
    var hex: String {
        let color = resolve(in: EnvironmentValues())
        return RGB(red: Double(color.red), green: Double(color.green), blue: Double(color.blue)).hex
    }
}
#endif
