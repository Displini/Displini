import DispliniKit
import Foundation
import SwiftData

/// A task the assistant proposes. Nothing is planned until the person adds it.
struct TaskSuggestion: Identifiable {
    let id = UUID()
    let title: String
    let emoji: String
    let day: DayKey
    let start: Int
    let duration: Int
    let steps: [String]
    /// The reminder this would schedule, or nil for a new task.
    let reminderID: UUID?
    var isAdded = false
}

struct ChatMessage: Identifiable {
    let id = UUID()
    let isFromPerson: Bool
    let text: String
    var suggestions: [TaskSuggestion] = []
}

/// What a language model answers, before its times are checked against the day.
struct ModelReply: Sendable {
    struct Item: Sendable {
        let title: String
        let emoji: String
        /// Minutes after midnight.
        let start: Int?
        let duration: Int
        let steps: [String]
    }

    let message: String
    let items: [Item]
}

@MainActor
@Observable
final class Assistant {
    private(set) var messages: [ChatMessage] = []
    private(set) var isThinking = false
    @ObservationIgnored private let model = OnDeviceModel()
    /// Goes up when the conversation is cleared, so an answer that arrives later is dropped.
    @ObservationIgnored private var conversation = 0

    var availability: OnDeviceModel.Availability { model.availability }

    func ask(_ question: String, on day: DayKey, events: [CalendarEntry], context: ModelContext) async {
        guard !isThinking else { return }
        messages.append(ChatMessage(isFromPerson: true, text: question))
        isThinking = true
        let asked = conversation
        defer { isThinking = false }

        do {
            let situation = Situation(day: day, events: events, context: context)
            let reply = try await model.answer(question, situation: situation.summary)
            guard asked == conversation else { return }
            messages.append(ChatMessage(
                isFromPerson: false,
                text: reply.message,
                suggestions: situation.place(reply.items)
            ))
        } catch {
            print("The assistant could not answer: \(error)")
            guard asked == conversation else { return }
            messages.append(ChatMessage(
                isFromPerson: false,
                text: String(localized: "I couldn't answer that. Try asking it in a different or shorter way.")
            ))
        }
    }

    /// Forgets the conversation, on screen and in the model.
    func clear() {
        conversation += 1
        messages = []
        model.forget()
    }

    /// Puts open reminders into the day's free time. Works on every device, because it needs no language model.
    func planReminders(on day: DayKey, events: [CalendarEntry], context: ModelContext) {
        let situation = Situation(day: day, events: events, context: context)
        let suggestions = situation.placeReminders(limit: 5)
        messages.append(ChatMessage(isFromPerson: true, text: String(localized: "Plan my reminders")))
        messages.append(ChatMessage(
            isFromPerson: false,
            text: suggestions.isEmpty
                ? String(localized: "There is nothing to plan. You have no open reminders, or this day is full.")
                : String(localized: "Your reminders fit into your free time like this. Important ones go first."),
            suggestions: suggestions
        ))
    }

    func add(_ suggestion: TaskSuggestion, context: ModelContext) {
        guard let message = messages.firstIndex(where: { $0.suggestions.contains { $0.id == suggestion.id } }),
              let index = messages[message].suggestions.firstIndex(where: { $0.id == suggestion.id }),
              !messages[message].suggestions[index].isAdded
        else { return }
        messages[message].suggestions[index].isAdded = true
        Haptics.play(.success)

        if let id = suggestion.reminderID {
            let descriptor = FetchDescriptor<PlannerTask>(predicate: #Predicate { $0.id == id })
            // It may have been deleted or scheduled since.
            guard let reminder = try? context.fetch(descriptor).first, reminder.day == nil else { return }
            reminder.day = suggestion.day
            reminder.startMinute = suggestion.start
        } else {
            let task = PlannerTask(title: suggestion.title, day: suggestion.day)
            task.emoji = suggestion.emoji
            task.startMinute = suggestion.start
            task.durationMinutes = suggestion.duration
            task.checklist = suggestion.steps.map { ChecklistItem(text: $0) }
            context.insert(task)
        }
        context.saveNow()
    }
}

/// The day the assistant is asked about.
@MainActor
private struct Situation {
    let day: DayKey
    let tasks: [PlannerTask]
    let reminders: [PlannerTask]
    let events: [CalendarEntry]
    let trackers: [TrackerItem]

    init(day: DayKey, events: [CalendarEntry], context: ModelContext) {
        self.day = day
        self.events = events
        trackers = TrackerData(context: context).items(on: day)
        let all = (try? context.fetch(FetchDescriptor<PlannerTask>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        tasks = all.filter { $0.occurs(on: day) }.sorted { ($0.startMinute ?? -1) < ($1.startMinute ?? -1) }
        reminders = all.filter { $0.day == nil && $0.completedAt == nil }
    }

    private var isToday: Bool { day == DayKey(Date()) }
    private var earliest: Int { isToday ? TimeText.nextQuarterHour() : 9 * 60 }
    private var busy: [TimelineItem] {
        tasks.compactMap(\.timelineItem) + events.compactMap(\.timelineItem) + trackers.compactMap(\.timelineItem)
    }

    /// Kept short, because the on-device model reads a limited amount of text.
    var summary: String {
        var lines = ["Day: \(day.date().formatted(date: .complete, time: .omitted))"]
        lines.append(isToday ? "Current time: \(Self.clock(TimeText.minute(of: Date())))" : "This day is not today.")
        lines.append("Planned:")
        lines += tasks.prefix(20).map { task in
            let time = task.timelineItem.map { "\(Self.clock($0.start))-\(Self.clock($0.end))" } ?? "all day"
            return "- \(time) \(task.title)\(task.isCompleted(on: day) ? " (done)" : "")"
        }
        lines += events.prefix(10).map { event in
            "- \(event.isAllDay ? "all day" : "\(Self.clock(event.start))-\(Self.clock(event.end))") \(event.title) (calendar)"
        }
        // Health entries stay out of the conversation.
        let shared = trackers.filter { $0.feature != .cycle && $0.feature != .medication }
        lines += shared.prefix(10).map { item in
            let time = item.timelineItem.map { "\(Self.clock($0.start))-\(Self.clock($0.end))" } ?? "all day"
            return "- \(time) \(item.title)"
        }
        if tasks.isEmpty && events.isEmpty && shared.isEmpty { lines.append("- nothing") }
        if !reminders.isEmpty {
            lines.append("Reminders without a day:")
            lines += reminders.prefix(10).map { "- \($0.title)\($0.isImportant ? " (important)" : "")" }
        }
        return lines.joined(separator: "\n")
    }

    /// Moves each proposal to free time, since a model is not reliable at avoiding overlaps.
    func place(_ items: [ModelReply.Item]) -> [TaskSuggestion] {
        var busy = busy
        return items.prefix(8).compactMap { item in
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            let reminder = reminders.first { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }
            let duration = reminder?.durationMinutes ?? min(480, max(5, item.duration))
            let wanted = min(max(item.start ?? earliest, isToday ? earliest : 0), Timeline.minutesPerDay - 5)
            let start = Timeline.firstFreeStart(from: wanted, duration: duration, among: busy)
            let id = UUID()
            busy.append(TimelineItem(id: id.uuidString, start: start, duration: duration))
            return TaskSuggestion(
                title: title, emoji: reminder?.emoji ?? item.emoji, day: day, start: start,
                duration: duration, steps: item.steps, reminderID: reminder?.id
            )
        }
    }

    func placeReminders(limit: Int) -> [TaskSuggestion] {
        var busy = busy
        let ordered = reminders.filter(\.isImportant) + reminders.filter { !$0.isImportant }
        return ordered.prefix(limit).compactMap { reminder in
            let duration = reminder.durationMinutes
            let start = Timeline.firstFreeStart(from: earliest, duration: duration, among: busy)
            let item = TimelineItem(id: reminder.id.uuidString, start: start, duration: duration)
            // A full day gives back a taken time, or one that runs past midnight.
            guard start + duration <= Timeline.minutesPerDay,
                  !busy.contains(where: { $0.start < item.end && item.start < $0.end })
            else { return nil }
            busy.append(item)
            return TaskSuggestion(
                title: reminder.title, emoji: reminder.emoji, day: day, start: start,
                duration: duration, steps: [], reminderID: reminder.id
            )
        }
    }

    /// Always 24-hour, so the model reads one format.
    private static func clock(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}
