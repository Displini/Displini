import Foundation
import SwiftData

/// One thing to do on one day.
///
/// Every property has a default and nothing is marked unique, because iCloud
/// sync requires both.
@Model
public final class PlannerTask {
    public static let defaultDuration = 30

    public var id: UUID = UUID()
    public var title: String = ""
    public var emoji: String = "📝"
    public var colorHex: String = "30C4FF"
    public var notes: String = ""
    /// See `DayKey.string`.
    public var dayString: String = ""
    /// Minutes after midnight, or nil for an all-day task.
    public var startMinute: Int?
    public var durationMinutes: Int = 30
    /// Minutes before the start, or nil for no alert.
    public var alertMinutesBefore: Int?
    public var completedAt: Date?
    public var createdAt: Date = Date()

    public init(
        title: String,
        emoji: String = "📝",
        colorHex: String = "30C4FF",
        notes: String = "",
        day: DayKey,
        startMinute: Int? = nil,
        durationMinutes: Int = 30,
        alertMinutesBefore: Int? = nil
    ) {
        self.title = title
        self.emoji = emoji
        self.colorHex = colorHex
        self.notes = notes
        self.dayString = day.string
        self.startMinute = startMinute
        self.durationMinutes = durationMinutes
        self.alertMinutesBefore = alertMinutesBefore
    }

    public var day: DayKey? {
        get { DayKey(dayString) }
        set { dayString = newValue?.string ?? "" }
    }

    public var isCompleted: Bool { completedAt != nil }

    public var timelineItem: TimelineItem? {
        startMinute.map { TimelineItem(id: id, start: $0, duration: durationMinutes, createdAt: createdAt) }
    }
}
