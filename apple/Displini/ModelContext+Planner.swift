import DispliniKit
import Foundation
import SwiftData

extension ModelContext {
    /// Saves and brings the waiting alerts, linked reminders and widgets up to date. Call it after every change.
    ///
    /// Autosave runs a while after a change, so quitting right away would lose it.
    @MainActor
    func saveNow() {
        do {
            try save()
        } catch {
            // The change stays in memory, and autosave tries again.
            assertionFailure("Could not save: \(error)")
        }
        ReminderStore.shared.sync(self)
        Notifications.reschedule(from: self)
        WidgetUpdates.write(from: self)
    }

    /// Deletes a task, and offers to undo that.
    @MainActor
    func remove(_ task: PlannerTask) {
        Haptics.play(.warning)
        deleteWithUndo(task, title: task.title)
        saveNow()
    }

    /// Puts tasks on another day. They keep their time, unless it has passed already.
    @MainActor
    func move(_ tasks: [PlannerTask], to day: DayKey) {
        let now = Date()
        for task in tasks {
            if let start = task.startMinute, day == DayKey(now), start < TimeText.minute(of: now) {
                task.startMinute = suggestedStart(on: day, duration: task.durationMinutes)
            }
            // Only now, so that it isn't in its own way.
            task.day = day
        }
        saveNow()
    }

    /// Where a new task goes: from now on today or 9:00 on other days, in the first free time.
    @MainActor
    func suggestedStart(on day: DayKey, duration: Int = PlannerTask.defaultDuration) -> Int {
        let key = day.string
        let descriptor = FetchDescriptor<PlannerTask>(
            predicate: #Predicate { $0.dayString == key || $0.repeatRaw != nil }
        )
        let tasks = ((try? fetch(descriptor)) ?? []).filter { $0.occurs(on: day) }
        return Timeline.firstFreeStart(
            from: day == DayKey(Date()) ? TimeText.nextQuarterHour() : 9 * 60,
            duration: duration,
            among: tasks.compactMap(\.timelineItem)
                + TrackerData(context: self).items(on: day).compactMap(\.timelineItem)
        )
    }
}
