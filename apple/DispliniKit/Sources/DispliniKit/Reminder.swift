import Foundation

public enum Reminder {
    /// Choices offered when adding a task, in minutes before it starts.
    public static let leadTimes = [0, 5, 15, 30, 60, 1440]

    /// When to alert someone, as a wall-clock time.
    ///
    /// The result has no time zone, so a 9:00 task alerts at 9:00 wherever they are.
    public static func fireTime(day: DayKey, startMinute: Int, minutesBefore: Int) -> DateComponents {
        let total = startMinute - minutesBefore
        let dayOffset = Int((Double(total) / Double(Timeline.minutesPerDay)).rounded(.down))
        let minute = total - dayOffset * Timeline.minutesPerDay
        let fireDay = day.adding(days: dayOffset)
        return DateComponents(
            year: fireDay.year,
            month: fireDay.month,
            day: fireDay.day,
            hour: minute / 60,
            minute: minute % 60
        )
    }
}
