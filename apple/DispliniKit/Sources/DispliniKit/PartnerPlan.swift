import Foundation

/// What someone's partner gets to see: the coming days, without anything that is only for themselves.
///
/// It is made from tasks and work or school hours and nothing else, so medication, the cycle, food, sleep, sport and
/// the journal can't end up in it. Notes, places, photos and checklists of a task stay out as well.
public struct PartnerPlan: Codable, Hashable, Sendable {
    public static let dayCount = 7

    public var name: String
    public var updatedAt: Date
    public var days: [WatchPlan.Day]

    /// - Parameters:
    ///   - schedules: Empty when the person doesn't share their hours. Workouts are left out.
    ///   - hidden: The ids of tasks and of own calendars that the partner may not see.
    public init(
        name: String, from today: DayKey, tasks: [PlannerTask], schedules: [WeeklyBlock] = [],
        hidden: Set<UUID> = [], updatedAt: Date = Date()
    ) {
        self.name = name
        self.updatedAt = updatedAt
        let tasks = tasks.filter { $0.isShared(hidden: hidden) }
        let schedules = schedules.filter { $0.kind != .workout }
        days = (0..<Self.dayCount).map { today.adding(days: $0) }.map { day in
            let hours = schedules.filter { $0.occurs(on: day) }.map { block in
                WatchPlan.Item(
                    id: block.id.uuidString, title: block.name, emoji: block.emoji, colorHex: block.colorHex,
                    start: block.start, duration: block.duration, isCheckable: false
                )
            }
            let planned = tasks.filter { $0.occurs(on: day) }.map { task in
                WatchPlan.Item(
                    id: task.id.uuidString, title: task.title, emoji: task.emoji, colorHex: task.colorHex,
                    start: task.startMinute, duration: task.durationMinutes, isImportant: task.isImportant,
                    isDone: task.isCompleted(on: day)
                )
            }
            return WatchPlan.Day(day, items: hours + planned)
        }
    }
}

extension PlannerTask {
    public func isShared(hidden: Set<UUID>) -> Bool {
        !hidden.contains(id) && !(calendarID.map(hidden.contains) ?? false)
    }
}
