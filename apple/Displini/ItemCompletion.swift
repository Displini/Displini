import DispliniKit
import Foundation
import SwiftData

extension ModelContext {
    /// Ticks off a task, dose, workout or routine from outside the app's own screens, such as on the watch.
    ///
    /// `itemID` is the id of a `PlannerTask` or a `TrackerItem`. One that no longer exists, or not on that day,
    /// was deleted or moved in the meantime, and is left alone.
    @MainActor
    func setDone(_ done: Bool, itemID: String, on day: DayKey) {
        if let id = UUID(uuidString: itemID) {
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
