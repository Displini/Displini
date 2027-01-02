import DispliniKit
import Foundation
import SwiftData

extension ModelContext {
    /// Ticks off a task, habit, dose, workout or routine from outside the app's own screens, such as on the watch.
    ///
    /// `itemID` is the id of a `PlannerTask`, a `Habit` or a `TrackerItem`. One that no longer exists, or not on that day,
    /// was deleted or moved in the meantime, and is left alone.
    @MainActor
    func setDone(_ done: Bool, itemID: String, on day: DayKey) {
        let id = UUID(uuidString: itemID)
        if let id, let habit = try? fetch(FetchDescriptor<Habit>(predicate: #Predicate { $0.id == id })).first {
            guard habit.isDone(on: day) != done else { return }
            habit.setDone(done, on: day)
        } else if let id {
            let descriptor = FetchDescriptor<PlannerTask>(predicate: #Predicate { $0.id == id })
            guard let task = try? fetch(descriptor).first,
                  task.repeatRule == nil || task.occurs(on: day) || task.schedule?.isDue(on: day) == true,
                  task.isCompleted(on: day) != done else { return }
            task.setCompleted(done, on: day)
        } else {
            guard let item = TrackerData(context: self).items(on: day).first(where: { $0.id == itemID }),
                  item.isCheckable, item.isDone(on: day) != done else { return }
            item.setDone(done, on: day)
        }
        saveNow()
    }
}
