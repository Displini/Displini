import Foundation
import SwiftData

public struct ChecklistItem: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var text: String

    public init(id: UUID = UUID(), text: String = "") {
        self.id = id
        self.text = text
    }

    /// What ticking off items means for what they belong to: done, not done, or nil when nothing changes.
    /// Someone can still complete it by hand with items left.
    public static func completion(wasDone: Bool, isDone: Bool, isCompleted: Bool) -> Bool? {
        isDone != wasDone && isDone != isCompleted ? isDone : nil
    }
}

/// Something to do, on one day, on repeating days, or without a day yet.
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
    public var isImportant: Bool = false
    /// The first day, see `DayKey.string`. Empty for a reminder that is not scheduled yet.
    public var dayString: String = ""
    /// Minutes after midnight, or nil for an all-day task.
    public var startMinute: Int?
    public var durationMinutes: Int = 30
    /// Minutes before the start, or nil for no alert.
    public var alertMinutesBefore: Int?
    /// The `TaskCalendar` it belongs to. A calendar that no longer exists counts as none.
    public var calendarID: UUID?
    /// More alerts, also in minutes before the start. They only count next to the first one.
    public var extraAlerts: [Int] = []
    public var createdAt: Date = Date()
    /// When it was done. Repeating tasks use `completedDays`.
    public var completedAt: Date?

    /// A `RepeatRule`, or nil for a task that happens once.
    public internal(set) var repeatRaw: String?
    /// The days of the week for `RepeatRule.picksWeekdays`, or empty for the weekday of the first day.
    public var repeatWeekdays: [Int] = []
    /// Every so many days, weeks, months or years, see `repeats`.
    public var repeatInterval: Int = 1
    /// The `RepeatUnit` for `RepeatRule.afterDone`. The other rules have their own.
    public var afterDoneUnitRaw: String = "day"
    /// The last day of a repeating task, or empty for no end.
    public var repeatEndString: String = ""
    public var completedDays: [String] = []
    public var skippedDays: [String] = []

    public var checklist: [ChecklistItem] = []
    /// See `checkKey`.
    public internal(set) var checkedItems: [String] = []

    /// Where it is, see `place`.
    public var placeName: String = ""
    public var placeAddress: String = ""
    public var placeLatitude: Double?
    public var placeLongitude: Double?

    public init(title: String, day: DayKey? = nil) {
        self.title = title
        self.dayString = day?.string ?? ""
    }

    public var day: DayKey? {
        get { DayKey(dayString) }
        set { dayString = newValue?.string ?? "" }
    }

    // MARK: Repeating

    public var repeatRule: RepeatRule? {
        get { repeatRaw.flatMap(RepeatRule.init) }
        set {
            guard newValue != repeatRule else { return }
            if newValue == .afterDone || repeatRule == .afterDone { return changeToOrFromAfterDone(newValue) }
            let wasRepeating = repeatRaw != nil
            repeatRaw = newValue?.rawValue
            repeatEndString = ""
            skippedDays = []
            // Carries the first day's progress over, because the two kinds store it differently.
            if !wasRepeating, newValue != nil {
                completedDays = completedAt == nil ? [] : [dayString]
                completedAt = nil
                checkedItems = checkedItems.map { "\($0)@\(dayString)" }
            } else if wasRepeating, newValue == nil {
                completedAt = completedDays.contains(dayString) ? Date() : nil
                completedDays = []
                let suffix = "@\(dayString)"
                checkedItems = checkedItems.filter { $0.hasSuffix(suffix) }.map { String($0.dropLast(suffix.count)) }
            }
        }
    }

    /// The whole choice at once. Set the first day before it, see `RepeatChoice.firstDay`.
    public var repeats: RepeatChoice {
        get {
            RepeatChoice(
                rule: repeatRule, interval: repeatInterval, afterDoneUnit: RepeatUnit(rawValue: afterDoneUnitRaw) ?? .day,
                weekdays: repeatWeekdays
            )
        }
        set {
            repeatRule = newValue.rule(instead: repeatRule)
            repeatInterval = newValue.count
            afterDoneUnitRaw = (newValue.kind == .afterDone ? newValue.unit : .day).rawValue
            repeatWeekdays = repeatRule?.picksWeekdays ?? false ? newValue.weekdays.sorted() : []
        }
    }

    /// Keeps the progress of every day, because `RepeatRule.afterDone` stores the checklist in its own way.
    private func changeToOrFromAfterDone(_ rule: RepeatRule?) {
        let open = schedule?.openDay
        // A task that happens once keeps one day: the one that is still open.
        if rule == nil, let open { dayString = open.string }
        let days = repeatRaw == nil ? [dayString] : Set(completedDays).union([dayString, open?.string ?? dayString]).sorted()
        let done = days.filter { isCompleted(on: DayKey($0)) }
        let checked = days.map { day in (day, checklist.filter { isChecked($0, on: DayKey(day)) }) }

        repeatRaw = rule?.rawValue
        repeatEndString = ""
        skippedDays = []
        completedDays = rule == nil ? [] : done
        completedAt = rule == nil && done.contains(dayString) ? (completedAt ?? Date()) : nil
        checkedItems = []
        for (day, items) in checked where rule != nil || day == dayString {
            for item in items { setChecked(true, item, on: DayKey(day)) }
        }
    }

    public var schedule: Schedule? {
        guard let day else { return nil }
        let picksWeekdays = repeatRule?.picksWeekdays ?? false
        return Schedule(
            start: day, rule: repeatRule, end: DayKey(repeatEndString), skipped: Set(skippedDays),
            weekdays: picksWeekdays && !repeatWeekdays.isEmpty ? Set(repeatWeekdays) : nil,
            interval: repeatInterval, afterDoneUnit: RepeatUnit(rawValue: afterDoneUnitRaw) ?? .day,
            done: repeatRule == .afterDone ? Set(completedDays) : []
        )
    }

    public func occurs(on day: DayKey) -> Bool {
        schedule?.occurs(on: day) ?? false
    }

    // MARK: Progress

    /// `day` matters only for repeating tasks, which are done one day at a time.
    public func isCompleted(on day: DayKey?) -> Bool {
        guard repeatRaw != nil, let day else { return completedAt != nil }
        return completedDays.contains(day.string)
    }

    public func setCompleted(_ done: Bool, on day: DayKey?) {
        guard repeatRaw != nil, let day else {
            completedAt = done ? Date() : nil
            return
        }
        completedDays.removeAll { $0 == day.string }
        if done { completedDays.append(day.string) }
    }

    public func isChecked(_ item: ChecklistItem, on day: DayKey?) -> Bool {
        checkedItems.contains(checkKey(item, on: day))
    }

    public func setChecked(_ checked: Bool, _ item: ChecklistItem, on day: DayKey?) {
        let key = checkKey(item, on: day)
        checkedItems.removeAll { $0 == key }
        if checked { checkedItems.append(key) }
    }

    /// Whether there is a checklist, and everything on it is checked.
    public func isChecklistDone(on day: DayKey?) -> Bool {
        !checklist.isEmpty && checklist.allSatisfy { isChecked($0, on: day) }
    }

    /// Checks or unchecks an item for someone. The last one also completes the task, and taking it back opens it again.
    /// Returns whether that happened.
    @discardableResult
    public func tick(_ item: ChecklistItem, _ checked: Bool, on day: DayKey?) -> Bool {
        let wasDone = isChecklistDone(on: day)
        setChecked(checked, item, on: day)
        return followChecklist(wasDone: wasDone, on: day)
    }

    /// The same after more changes at once. `wasDone` is `isChecklistDone` from before them.
    @discardableResult
    public func followChecklist(wasDone: Bool, on day: DayKey?) -> Bool {
        guard !checklist.isEmpty, let done = ChecklistItem.completion(
            wasDone: wasDone, isDone: isChecklistDone(on: day), isCompleted: isCompleted(on: day)
        ) else { return false }
        setCompleted(done, on: day)
        return true
    }

    /// Names a checklist item, with the day added for repeating tasks.
    private func checkKey(_ item: ChecklistItem, on day: DayKey?) -> String {
        guard repeatRaw != nil, let day else { return item.id.uuidString }
        if repeatRule == .afterDone {
            // Named after the time before, because the day itself moves along until it is done.
            let last = completedDays.filter { $0 < day.string }.max()
            return "\(item.id.uuidString)@" + (last.map { "after-\($0)" } ?? "first")
        }
        return "\(item.id.uuidString)@\(day.string)"
    }

    // MARK: Planning

    /// Takes one day out of a repeating task, and returns a task for just that day at another time.
    ///
    /// The caller inserts the copy with `ModelContext.insert(_:withPhotosOf:)`.
    public func detachedCopy(on day: DayKey, start: Int) -> PlannerTask {
        let copy = PlannerTask(title: title, day: day)
        copy.emoji = emoji
        copy.colorHex = colorHex
        copy.notes = notes
        copy.isImportant = isImportant
        copy.startMinute = start
        copy.durationMinutes = durationMinutes
        copy.alertMinutesBefore = alertMinutesBefore
        copy.calendarID = calendarID
        copy.extraAlerts = extraAlerts
        copy.place = place
        copy.checklist = checklist
        for item in checklist where isChecked(item, on: day) { copy.setChecked(true, item, on: day) }
        copy.setCompleted(isCompleted(on: day), on: day)
        skippedDays.append(day.string)
        return copy
    }

    public var timelineItem: TimelineItem? {
        startMinute.map {
            TimelineItem(id: id.uuidString, start: $0, duration: durationMinutes, createdAt: createdAt)
        }
    }

    /// The first alert.
    public var alertSource: AlertSource? { alertSources.first }

    /// One for each alert, all with their own id.
    public var alertSources: [AlertSource] {
        guard let schedule, let startMinute, let alertMinutesBefore else { return [] }
        let doneDays = Set(repeatRaw == nil ? (completedAt == nil ? [] : [dayString]) : completedDays)
        let extra = Set(extraAlerts).subtracting([alertMinutesBefore]).sorted()
        return ([alertMinutesBefore] + extra).enumerated().map { index, minutes in
            AlertSource(
                id: index == 0 ? id.uuidString : "\(id.uuidString)+\(minutes)",
                schedule: schedule, startMinute: startMinute, minutesBefore: minutes, doneDays: doneDays
            )
        }
    }
}
