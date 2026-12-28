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
        let tasks = TaskIndex((try? context.fetch(FetchDescriptor<PlannerTask>())) ?? [])
        let trackers = TrackerData(context: context)
        calendar.refresh()
        let events = calendar.entries(on: days)
        return WidgetSummary(
            days: days.map { day in
                // Anyone can see a home screen, so medication only counts, and cycle entries are left out.
                let items = trackers.items(on: day)
                let doses = items.filter { $0.feature == .medication && $0.isCheckable }
                let shown = items.filter { $0.feature != .medication && $0.feature != .cycle }
                return WidgetDay(
                    day: day.string,
                    entries: tasks.on(day).map { WidgetEntry($0, on: day) } + shown.map { WidgetEntry($0, on: day) }
                        + (events[day] ?? []).filter { calendar.isOnToDo($0) }.map(WidgetEntry.init),
                    hiddenDone: doses.filter { $0.isDone(on: day) }.count,
                    hiddenTotal: doses.count
                )
            },
            water: water(on: today, in: context),
            colors: WidgetColors(light: shade(.light), dark: shade(.dark))
        )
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
            id: event.id, title: event.title, emoji: "", colorHex: event.color.hex,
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
