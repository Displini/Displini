import DispliniKit
import SwiftData
import SwiftUI

struct TaskRow: View {
    @Environment(\.modelContext) private var context
    let task: PlannerTask
    /// The day this row is for, or nil for a reminder without one.
    let day: DayKey?
    @Binding var editor: EditorRequest?
    /// Adds "Move to Today" to the menu.
    var onMoveToToday: (() -> Void)?
    @State private var confirmsDelete = false

    private var color: Color { Color(hex: task.colorHex) }
    private var isDone: Bool { task.isCompleted(on: day) }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button { editor = .edit(task, day: day) } label: {
                HStack(spacing: 12) {
                    EmojiBadge(emoji: task.emoji, color: color, isDone: isDone)
                    details
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the task")

            Button { toggle() } label: {
                CheckMark(isDone: isDone)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDone ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
        }
        .padding(.vertical, 4)
        .contextMenu {
            if let onMoveToToday, !isDone {
                Button("Move to Today", systemImage: "calendar.badge.plus", action: onMoveToToday)
            }
            Button("Edit", systemImage: "pencil") { editor = .edit(task, day: day) }
            Button("Delete", systemImage: "trash", role: .destructive) {
                if task.repeatRule == nil { context.remove(task) } else { confirmsDelete = true }
            }
        }
        .deleteDialog(for: task, on: day, isPresented: $confirmsDelete)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                if let start = task.startMinute, let item = task.timelineItem, day != nil {
                    Text("\(TimeText.clock(start)) – \(TimeText.clock(item.end))")
                    if task.alertMinutesBefore != nil {
                        Image(systemName: "bell.fill").accessibilityLabel("Alert on")
                    }
                }
                if task.repeatRule != nil {
                    Image(systemName: "repeat").accessibilityLabel("Repeats")
                }
                if !task.checklist.isEmpty {
                    let checked = task.checklist.filter { task.isChecked($0, on: day) }.count
                    Label("\(checked) of \(task.checklist.count)", systemImage: "checklist")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                if task.isImportant {
                    Image(systemName: "flag.fill").font(.caption).foregroundStyle(.red)
                        .accessibilityLabel("Important")
                }
                Text(task.title)
                    .font(.headline)
                    .strikethrough(isDone)
                    .foregroundStyle(isDone ? .secondary : .primary)
            }
            if !task.notes.isEmpty {
                Text(task.notes).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private func toggle() {
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.snappy) { task.setCompleted(!isDone, on: day) }
        context.saveNow()
    }
}

struct EventRow: View {
    let event: CalendarEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar")
                .foregroundStyle(event.color)
                .frame(width: 46, height: 46)
                .background(event.color.opacity(0.18), in: .rect(cornerRadius: 15, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                if !event.isAllDay {
                    Text("\(TimeText.clock(event.start)) – \(TimeText.clock(event.end))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(event.title).font(.headline)
                Text(event.calendarName).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct EmojiBadge: View {
    let emoji: String
    let color: Color
    var isDone = false

    var body: some View {
        Text(emoji)
            .font(.title2)
            .frame(width: 46, height: 46)
            .background(
                LinearGradient(
                    colors: [color.opacity(0.6), color.opacity(0.28)], startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                in: .rect(cornerRadius: 15, style: .continuous)
            )
            .opacity(isDone ? 0.6 : 1)
            .accessibilityHidden(true)
    }
}

extension View {
    /// Asks which days to delete. `day` is the day the task was opened from.
    func deleteDialog(
        for task: PlannerTask,
        on day: DayKey?,
        isPresented: Binding<Bool>,
        onDelete: @escaping () -> Void = {}
    ) -> some View {
        modifier(DeleteDialog(task: task, day: day, isPresented: isPresented, onDelete: onDelete))
    }
}

private struct DeleteDialog: ViewModifier {
    @Environment(\.modelContext) private var context
    let task: PlannerTask
    let day: DayKey?
    @Binding var isPresented: Bool
    let onDelete: () -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog("Delete this repeating task?", isPresented: $isPresented, titleVisibility: .visible) {
            if let day {
                Button("This Day Only", role: .destructive) {
                    Haptics.play(.warning)
                    task.skippedDays.append(day.string)
                    context.saveNow()
                    onDelete()
                }
                if day != task.day {
                    Button("This and Future Days", role: .destructive) {
                        Haptics.play(.warning)
                        task.repeatEndString = day.adding(days: -1).string
                        context.saveNow()
                        onDelete()
                    }
                }
            }
            Button("All Days", role: .destructive) {
                context.remove(task)
                onDelete()
            }
        }
    }
}
