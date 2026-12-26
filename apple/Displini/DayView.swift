import DispliniKit
import SwiftData
import SwiftUI

struct DayView: View {
    @Environment(\.modelContext) private var context
    @Query private var tasks: [PlannerTask]
    @Binding private var editor: EditorRequest?
    private let day: DayKey

    init(day: DayKey, editor: Binding<EditorRequest?>) {
        self.day = day
        _editor = editor
        let key = day.string
        _tasks = Query(
            filter: #Predicate<PlannerTask> { $0.dayString == key },
            sort: \PlannerTask.createdAt
        )
    }

    var body: some View {
        if tasks.isEmpty {
            ContentUnavailableView {
                Label("Nothing planned", systemImage: "checklist")
            } description: {
                Text("Add a task to start building this day.")
            } actions: {
                Button("Add Task") { editor = .new(day: day, startMinute: context.suggestedStart(on: day)) }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(.black)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // Redraws each minute, so the timeline keeps up with the clock.
            TimelineView(.everyMinute) { clock in
                timeline(currentMinute: currentMinute(at: clock.date))
            }
        }
    }

    private func timeline(currentMinute: Int?) -> some View {
        let allDay = tasks.filter { $0.startMinute == nil }
        let byID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let rows = Timeline.rows(for: tasks.compactMap(\.timelineItem))

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !allDay.isEmpty {
                    Text("All day").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.bottom, 8)
                    ForEach(allDay) { task in
                        TaskRow(task: task, overlapsEarlier: false, progress: 0, height: 60,
                                onToggle: { toggle(task) }, onOpen: { editor = .edit(task) })
                            .contextMenu { menu(for: task) }
                    }
                    Divider().padding(.vertical, 12)
                }
                ForEach(rows) { row in
                    let progress = currentMinute.map { Timeline.progress(of: row, at: $0) } ?? (isPast ? 1 : 0)
                    switch row.content {
                    case .task(let id, let overlaps):
                        if let task = byID[id] {
                            TaskRow(task: task, overlapsEarlier: overlaps, progress: progress,
                                    height: Timeline.height(forDuration: task.durationMinutes),
                                    onToggle: { toggle(task) }, onOpen: { editor = .edit(task) })
                                .contextMenu { menu(for: task) }
                        }
                    case .freeTime:
                        FreeTimeRow(minutes: row.end - row.start, progress: progress) {
                            editor = .new(day: day, startMinute: row.start)
                        }
                    }
                }
            }
            .padding()
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func menu(for task: PlannerTask) -> some View {
        Button("Edit", systemImage: "pencil") { editor = .edit(task) }
        Button("Delete", systemImage: "trash", role: .destructive) {
            Notifications.cancel(task.id)
            withAnimation { context.delete(task) }
            context.saveNow()
        }
    }

    private func toggle(_ task: PlannerTask) {
        withAnimation(.snappy) { task.completedAt = task.isCompleted ? nil : Date() }
        context.saveNow()
        Notifications.update(for: task)
    }

    private var isPast: Bool { day < DayKey(Date()) }

    /// Nil unless this day is today.
    private func currentMinute(at date: Date) -> Int? {
        guard DayKey(date) == day else { return nil }
        let time = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (time.hour ?? 0) * 60 + (time.minute ?? 0)
    }
}
