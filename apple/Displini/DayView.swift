import DispliniKit
import SwiftData
import SwiftUI

/// The timeline of one day, with tasks and calendar events.
struct DayView: View {
    @Environment(\.modelContext) private var context
    @Environment(CalendarStore.self) private var calendar
    @Query private var candidates: [PlannerTask]
    @Binding private var editor: EditorRequest?
    private let day: DayKey

    init(day: DayKey, editor: Binding<EditorRequest?>) {
        self.day = day
        _editor = editor
        let key = day.string
        _candidates = Query(
            filter: #Predicate<PlannerTask> { $0.dayString == key || $0.repeatRaw != nil },
            sort: \PlannerTask.createdAt
        )
    }

    var body: some View {
        let tasks = candidates.filter { $0.occurs(on: day) }
        let events = calendar.entries(on: day)
        if tasks.isEmpty && events.isEmpty {
            ContentUnavailableView {
                Label("Nothing planned", systemImage: "checklist")
            } description: {
                Text("Add a task to start building this day.")
            } actions: {
                Button("Add Task") { editor = .newTask(day: day, startMinute: context.suggestedStart(on: day)) }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(.black)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // Redraws each minute, so the timeline keeps up with the clock.
            TimelineView(.everyMinute) { clock in
                timeline(tasks: tasks, events: events, currentMinute: currentMinute(at: clock.date))
            }
        }
    }

    private func timeline(tasks: [PlannerTask], events: [CalendarEntry], currentMinute: Int?) -> some View {
        let allDayTasks = tasks.filter { $0.startMinute == nil }
        let allDayEvents = events.filter(\.isAllDay)
        let tasksByID = Dictionary(tasks.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        let eventsByID = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let rows = Timeline.rows(for: tasks.compactMap(\.timelineItem) + eventsByID.values.compactMap(\.timelineItem))

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !allDayTasks.isEmpty || !allDayEvents.isEmpty {
                    Text("All day").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.bottom, 8)
                    ForEach(allDayEvents) { EventRow(event: $0, progress: 0, height: 52) }
                    ForEach(allDayTasks) { task in
                        TaskRow(task: task, day: day, height: 60, editor: $editor)
                    }
                    Divider().padding(.vertical, 12)
                }
                ForEach(rows) { row in
                    let progress = currentMinute.map { Timeline.progress(of: row, at: $0) } ?? (isPast ? 1 : 0)
                    switch row.content {
                    case .item(let id, let overlaps):
                        let height = Timeline.height(forDuration: row.end - row.start)
                        if let task = tasksByID[id] {
                            TaskRow(task: task, day: day, overlapsEarlier: overlaps, progress: progress,
                                    height: height, editor: $editor)
                        } else if let event = eventsByID[id] {
                            EventRow(event: event, progress: progress, height: height)
                        }
                    case .freeTime:
                        FreeTimeRow(minutes: row.end - row.start, progress: progress) {
                            editor = .newTask(day: day, startMinute: row.start)
                        }
                    }
                }
            }
            .padding()
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
    }

    private var isPast: Bool { day < DayKey(Date()) }

    /// Nil unless this day is today.
    private func currentMinute(at date: Date) -> Int? {
        DayKey(date) == day ? TimeText.minute(of: date) : nil
    }
}
