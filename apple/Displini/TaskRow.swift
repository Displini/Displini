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
    /// Shows a button to give it a day.
    var onSchedule: (() -> Void)?
    /// Adds "Move to Group" to the menu.
    var groups: [TaskCalendar] = []
    /// A quiet line below the title, such as when it was added.
    var detail: String?
    @State private var confirmsDelete = false
    /// Set right after flagging, to offer a reminder.
    @State private var flagged: PlannerTask?
    @Environment(\.dynamicTypeSize) private var size

    private var isDone: Bool { task.isCompleted(on: day) }
    private var hasAlert: Bool { task.startMinute != nil && day != nil && task.alertMinutesBefore != nil }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button { editor = .edit(task, day: day) } label: {
                HStack(spacing: 12) {
                    // Without it, a title in large text has room for its words.
                    if !size.isAccessibilitySize {
                        EmojiBadge(
                            emoji: task.emoji, isDone: isDone,
                            isFlagged: task.isImportant
                        )
                    }
                    details
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(task.isImportant ? Text("Important") : Text(verbatim: ""))
            .accessibilityHint("Opens the task")

            if let onSchedule, !isDone {
                Button(action: onSchedule) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.title3)
                        // The room it has does not grow with the text.
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.trailing, -12)
                .accessibilityLabel("Schedule \(task.title)")
            }

            Button { toggle() } label: {
                CheckMark(isDone: isDone)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel(isDone ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
        }
        .padding(.vertical, 4)
        .contextMenu {
            if let onMoveToToday, !isDone {
                Button("Move to Today", systemImage: "calendar.badge.plus", action: onMoveToToday)
            }
            Button(
                task.isImportant ? "Remove Flag" : "Flag as Important",
                systemImage: task.isImportant ? "flag.slash" : "flag"
            ) {
                Haptics.play(.selection)
                withAnimation(.feedback) { task.isImportant.toggle() }
                context.saveNow()
                if task.isImportant { flagged = task }
            }
            if !groups.isEmpty {
                Menu("Move to Group", systemImage: "folder") {
                    ForEach(groups) { group in
                        Button { move(to: group) } label: {
                            if group.id == task.calendarID {
                                Label(group.name, systemImage: "checkmark")
                            } else {
                                Text(group.name)
                            }
                        }
                    }
                    if groups.contains(where: { $0.id == task.calendarID }) {
                        Divider()
                        Button("No Group") { move(to: nil) }
                    }
                }
            }
            Button("Edit", systemImage: "pencil") { editor = .edit(task, day: day) }
            Button("Delete", systemImage: "trash", role: .destructive) {
                if task.repeatRule == nil { context.remove(task) } else { confirmsDelete = true }
            }
        }
        .deleteDialog(for: task, on: day, isPresented: $confirmsDelete)
        .offersReminder(for: $flagged, editor: $editor)
    }

    private func move(to group: TaskCalendar?) {
        Haptics.play(.selection)
        withAnimation(.move) { task.join(group) }
        context.saveNow()
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                // On its icon, unless large text has no room for that.
                if task.isImportant, size.isAccessibilitySize {
                    Image(systemName: "flag.fill").font(.caption).foregroundStyle(.red).accessibilityHidden(true)
                }
                Text(task.title)
                    .font(.headline)
                    .strikethrough(isDone)
                    .foregroundStyle(isDone ? Color.muted : .primary)
            }
            if let detail { Text(detail).font(.caption).foregroundStyle(Color.muted) }
            if let place = task.place { PlaceLine(place: place).font(.caption) }
            // In large text, the time gets a line of its own.
            let line = size.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
            line {
                if let start = task.startMinute, let item = task.timelineItem, day != nil {
                    Text("\(TimeText.clock(start)) – \(TimeText.clock(item.end))")
                        .lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
                }
                HStack(spacing: 8) {
                    if hasAlert { Image(systemName: "bell.fill").accessibilityLabel("Alert on") }
                    if task.repeatRule != nil { Image(systemName: "repeat").accessibilityLabel("Repeats") }
                    if !task.checklist.isEmpty {
                        let checked = task.checklist.filter { task.isChecked($0, on: day) }.count
                        // Not a label, which gets a wide column for its icon in a list.
                        HStack(spacing: 4) {
                            Image(systemName: "checklist").accessibilityHidden(true)
                            Text("\(checked) of \(task.checklist.count)").lineLimit(1)
                        }
                    }
                    PhotoCount(taskID: task.id)
                }
            }
            .font(.caption)
            .foregroundStyle(Color.muted)
            if !task.notes.isEmpty {
                Text(task.notes).font(.subheadline).foregroundStyle(Color.muted).lineLimit(2)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private func toggle() {
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.feedback) { task.setCompleted(!isDone, on: day) }
        context.saveNow()
    }
}

struct EventRow: View {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.isCompactCard) private var isCompact
    let event: CalendarEntry
    var alignment = VerticalAlignment.center

    var body: some View {
        let line = isCompact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: 12))
        line {
            if !size.isAccessibilitySize {
                EventBadge(event: event)
            }
            EventText(event: event)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// The icon of an event, as large as the one of a task.
struct EventBadge: View {
    let event: CalendarEntry
    var isDone = false

    var body: some View {
        EventIcon(event: event, emojiFont: .title2, symbolFont: .body)
            .frame(width: CardLayout.badge, height: CardLayout.badge)
            .iconCircle()
            .opacity(isDone ? 0.45 : 1)
            .accessibilityHidden(true)
    }
}

/// The name of an event, its time and its calendar.
struct EventText: View {
    @Environment(\.dynamicTypeSize) private var size
    let event: CalendarEntry
    var isDone = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(event.title)
                .font(.headline)
                .strikethrough(isDone)
                .foregroundStyle(isDone ? AnyShapeStyle(.lessImportant) : AnyShapeStyle(.primary))
            if !event.isAllDay {
                Text("\(TimeText.clock(event.start)) – \(TimeText.clock(event.end))")
                    .font(.caption)
                    .lineLimit(size.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.lessImportant)
            }
            Text(event.calendarName).font(.caption).foregroundStyle(.lessImportant)
        }
        .multilineTextAlignment(.leading)
    }
}

/// The emoji of a birthday or holiday. Any other event has a calendar in its own color.
struct EventIcon: View {
    @Environment(\.isOnFlow) private var isOnFlow
    let event: CalendarEntry
    let emojiFont: Font
    let symbolFont: Font

    var body: some View {
        if let emoji = event.emoji {
            Text(emoji).font(emojiFont)
        } else {
            Image(systemName: "calendar").font(symbolFont).foregroundStyle(isOnFlow ? Color.primary : event.color)
        }
    }
}

struct EmojiBadge: View {
    let emoji: String
    /// Only where someone picks it. In a list the circles are quiet.
    var color: Color?
    var isDone = false
    var isFlagged = false

    var body: some View {
        Text(emoji)
            .font(.title2)
            .frame(width: CardLayout.badge, height: CardLayout.badge)
            .iconCircle(color)
            .opacity(isDone ? 0.45 : 1)
            .overlay(alignment: .topLeading) { if isFlagged { PriorityFlag().offset(x: -4, y: -4) } }
            .accessibilityHidden(true)
    }
}

/// Marks something important, at the top left of its icon.
struct PriorityFlag: View {
    var body: some View {
        Image(systemName: "flag.fill")
            .font(.system(size: 11))
            .foregroundStyle(.red)
            .frame(width: 20, height: 20)
            .background { Circle().fill(Color("Card")).strokeBorder(Color("Track")) }
            .transition(.scale(scale: 0.6).combined(with: .opacity))
            .accessibilityHidden(true)
    }
}

extension View {
    /// Asks whether to delete a task, and which days of one that repeats. `day` is the day the task was opened from.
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
        let repeats = task.repeatRule != nil
        content.confirmationDialog(
            repeats ? "Delete this repeating task?" : "Delete this task?",
            isPresented: $isPresented, titleVisibility: .visible
        ) {
            if repeats, let day {
                Button("This Day Only", role: .destructive) {
                    Haptics.play(.warning)
                    context.skip(task, on: day)
                    context.saveNow()
                    onDelete()
                }
                if day != task.day {
                    Button("This and Future Days", role: .destructive) {
                        Haptics.play(.warning)
                        context.end(task, before: day)
                        context.saveNow()
                        onDelete()
                    }
                }
            }
            Button(repeats ? "All Days" : "Delete Task", role: .destructive) {
                context.remove(task)
                onDelete()
            }
        }
    }
}
