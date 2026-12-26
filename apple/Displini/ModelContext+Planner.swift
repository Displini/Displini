import DispliniKit
import Foundation
import SwiftData

extension ModelContext {
    /// Autosave runs a while after a change, so quitting right away would lose it.
    func saveNow() {
        do {
            try save()
        } catch {
            // The change stays in memory, and autosave tries again.
            assertionFailure("Could not save: \(error)")
        }
    }

    /// Where a new task goes: from now on today or 9:00 on other days, in the first free half hour.
    func suggestedStart(on day: DayKey) -> Int {
        let key = day.string
        let tasks = (try? fetch(FetchDescriptor<PlannerTask>(predicate: #Predicate { $0.dayString == key }))) ?? []
        let earliest = day == DayKey(Date()) ? TimeText.nextQuarterHour() : 9 * 60
        return Timeline.firstFreeStart(
            from: earliest,
            duration: PlannerTask.defaultDuration,
            among: tasks.compactMap(\.timelineItem)
        )
    }
}
