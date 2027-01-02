import DispliniKit
import SwiftData
import SwiftUI

/// A task on the timeline. Tapping it marks it as done, and swiping it shows the button to edit it.
struct TaskCard: View {
    @Environment(\.modelContext) private var context
    @Environment(TaskDrag.self) private var drag
    @Environment(\.dynamicTypeSize) private var size
    let task: PlannerTask
    let day: DayKey
    let overlapsEarlier: Bool
    /// Set only while the task is going on.
    let minutesLeft: Int?
    @Binding var editor: EditorRequest?
    @Environment(\.isSideBySide) private var isSideBySide
    @Environment(\.isInScrollingRow) private var isInScrollingRow
    @Environment(\.isCompactCard) private var isCompact
    @Environment(\.cardPiece) private var piece
    @State private var confirmsDelete = false

    private static let compactButton = 32.0

    private var isDone: Bool { task.isCompleted(on: day) }

    /// Whether the card has the flowing colour. When it is done, it is as calm as the others.
    private var isNow: Bool { minutesLeft != nil && !isDone }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let line = isCompact
                ? AnyLayout(ZStackLayout(alignment: .topTrailing)) : AnyLayout(HStackLayout(alignment: .top, spacing: 4))
            line {
                doneButton

                if showsPencil {
                    Button { edit() } label: {
                        Image(systemName: "pencil")
                            .foregroundStyle(.lessImportant)
                            .frame(width: isCompact ? Self.compactButton : 36, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(height: CardLayout.badge)
                    .accessibilityLabel("Edit \(task.title)")
                    .help("Edit")
                }
            }
            if piece?.isFirst != false {
                if !task.checklist.isEmpty { checklist }
                TaskExtras(task: task)
            }
            // Ticked off, it keeps the room, so what is below doesn't jump up.
            if let minutesLeft, let time = task.timelineItem {
                Spacer(minLength: 0)
                ElapsedLine(minutesLeft: minutesLeft, from: piece?.start ?? time.start, to: piece?.end ?? time.end)
                    .opacity(isNow ? 1 : 0)
                    .padding(.bottom, 4)
            }
        }
        .overlayPreferenceValue(PlaceBounds.self) { anchor in
            GeometryReader { space in
                if let anchor, let place = task.place { PlaceButton(place: place, bounds: space[anchor]) }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, isCompact ? 8 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .flowBackground(isOn: isNow)
        .contentShape(.rect)
        .movesInTime(task)
        #if os(macOS)
        .contextMenu {
            Button("Edit", systemImage: "pencil", action: edit)
            Button("Delete", systemImage: "trash", role: .destructive, action: delete)
        }
        #endif
        .swipesToEdit(task, isOn: !isInScrollingRow, onEdit: edit, onDelete: delete)
        .deleteDialog(for: task, on: day, isPresented: $confirmsDelete)
    }

    /// When not all cards fit, a swipe goes to the next one instead of to the buttons.
    private var showsPencil: Bool {
        #if os(macOS)
        true
        #else
        isInScrollingRow
        #endif
    }

    private var doneButton: some View {
        Button(action: toggle) {
            CardLine(isDone: isDone, buttonWidth: showsPencil ? Self.compactButton : 0) {
                // Without it, a title in large text has room for its words.
                if !size.isAccessibilitySize {
                    EmojiBadge(
                        emoji: task.emoji, color: Color(hex: task.colorHex), isDone: isDone, isFlagged: task.isImportant
                    )
                }
            } details: {
                details
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressCard)
        .accessibilityLabel(isDone ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
        .accessibilityValue(time)
        .modifier(SpokenDetails(facts: facts, notes: task.notes))
        .accessibilityAction(named: "Move earlier") { step(later: false) }
        .accessibilityAction(named: "Move later") { step(later: true) }
        .accessibilityAction(named: "Edit") { edit() }
        .accessibilityAction(named: "Delete") { delete() }
    }

    private func edit() { editor = .edit(task, day: day) }

    private func delete() {
        if task.repeatRule == nil { withAnimation(.feedback) { context.remove(task) } } else { confirmsDelete = true }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(task.title)
                .font(.headline)
                .strikethrough(isDone)
                .foregroundStyle(isDone ? AnyShapeStyle(.lessImportant) : AnyShapeStyle(.primary))
                .fixedSize(horizontal: false, vertical: true)
            if let place = task.place {
                PlaceLine(place: place).font(.footnote).anchorPreference(key: PlaceBounds.self, value: .bounds) { $0 }
            }
            if let time = task.timelineItem {
                CardTime(time: timeText(time), minutesLeft: isDone || isCompact ? nil : minutesLeft)
                    .font(.footnote)
                    .foregroundStyle(.lessImportant)
            }
            if !task.notes.isEmpty {
                Text(task.notes).font(.footnote).foregroundStyle(.lessImportant).lineLimit(2)
            }
            if hasSymbols {
                HStack(spacing: 8) {
                    // On its icon, unless large text has no room for that.
                    if task.isImportant, size.isAccessibilitySize {
                        Image(systemName: "flag.fill").foregroundStyle(.red)
                    }
                    if task.alertMinutesBefore != nil { Image(systemName: "bell.fill") }
                    if task.repeatRule != nil { Image(systemName: "repeat") }
                    if showsOverlap { Label("Overlaps", systemImage: "exclamationmark.triangle") }
                }
                .font(.caption)
                .foregroundStyle(.lessImportant)
            }
        }
        .multilineTextAlignment(.leading)
        // The row grows with large text. Otherwise the time and the notes are cut off.
        .fixedSize(horizontal: false, vertical: true)
    }

    private func timeText(_ time: TimelineItem) -> String {
        let start = piece?.start ?? time.start, end = piece?.end ?? time.end
        let span = "\(TimeText.clock(start)) – \(TimeText.clock(end))"
        if isCompact || (minutesLeft != nil && !isDone) { return span }
        return "\(span), \(TimeText.duration(end - start))"
    }

    private var checklist: some View {
        TaskChecklist(task: task, day: day)
            .padding(.leading, size.isAccessibilitySize || isCompact ? 0 : CardLayout.titleLeading)
    }

    private var hasSymbols: Bool {
        (task.isImportant && size.isAccessibilitySize) || task.alertMinutesBefore != nil || task.repeatRule != nil
            || showsOverlap
    }

    /// Next to each other, it can be seen.
    private var showsOverlap: Bool { overlapsEarlier && !isSideBySide }

    /// What the small symbols say, for VoiceOver.
    private var facts: String {
        var facts: [String] = []
        if task.isImportant { facts.append(String(localized: "Important")) }
        if task.alertMinutesBefore != nil { facts.append(String(localized: "Alert on")) }
        if task.repeatRule != nil { facts.append(String(localized: "Repeats")) }
        if overlapsEarlier { facts.append(String(localized: "Overlaps")) }
        return facts.joined(separator: ", ")
    }

    private var time: String {
        piece?.text ?? task.timelineItem.map { "\(TimeText.clock($0.start)) – \(TimeText.clock($0.end))" } ?? ""
    }

    private func step(later: Bool) {
        guard let start = task.startMinute else { return }
        let moved = Timeline.stepped(start, later: later)
        if moved != start { drag.move = TaskDrag.Move(task: task, start: moved) }
    }

    private func toggle() {
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.feedback) { task.setCompleted(!isDone, on: day) }
        context.saveNow()
    }
}

/// What VoiceOver says about a task when someone asks for more.
private struct SpokenDetails: ViewModifier {
    let facts: String
    let notes: String

    func body(content: Content) -> some View {
        let details: Text? = facts.isEmpty ? nil : Text(facts)
        let notes: Text? = notes.isEmpty ? nil : Text(notes)
        content
            .accessibilityCustomContent(AccessibilityCustomContentKey("Details"), details)
            .accessibilityCustomContent(AccessibilityCustomContentKey("Notes"), notes)
    }
}

/// When something is, and how long it still takes. That goes on a line of its own when it doesn't fit next to it.
struct CardTime: View {
    let time: String
    let minutesLeft: Int?

    var body: some View {
        if let minutesLeft {
            let left = TimeText.duration(minutesLeft)
            ViewThatFits(in: .horizontal) {
                Text("\(time), \(left) left").rolls(minutesLeft).lineLimit(1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(time).monospacedDigit()
                    Text("\(left) left").rolls(minutesLeft)
                }
            }
        } else {
            Text(time).monospacedDigit()
        }
    }
}

/// A calendar event on the timeline. Tapping it ticks it off in Displini only.
struct EventCard: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.isCompactCard) private var isCompact
    @Environment(\.isSideBySide) private var isSideBySide
    let event: CalendarEntry
    /// Set only while it is going on.
    let minutesLeft: Int?

    /// Next to something else, that is what has the flowing colour.
    private var isNow: Bool { minutesLeft != nil && !isSideBySide && !isDone }

    private var isDone: Bool { store.isDone(event) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if event.isCheckable {
                Button { store.toggle(event) } label: {
                    CardLine(isDone: isDone) {
                        if !size.isAccessibilitySize { EventBadge(event: event, isDone: isDone) }
                    } details: {
                        EventText(event: event, isDone: isDone)
                    }
                    .padding(.vertical, 4)
                    .contentShape(.rect)
                }
                .buttonStyle(.pressCard)
                .accessibilityLabel(isDone ? "Mark \(event.title) as not done" : "Mark \(event.title) as done")
                .accessibilityValue("\(TimeText.clock(event.start)) – \(TimeText.clock(event.end)), \(event.calendarName)")
            } else {
                EventRow(event: event, alignment: .top)
            }
            if isNow, let minutesLeft {
                Spacer(minLength: 0)
                ElapsedLine(minutesLeft: minutesLeft, from: event.start, to: event.end).padding(.bottom, 8)
            }
        }
        .padding(.horizontal, isCompact ? 8 : 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .flowBackground(isOn: isNow)
        .contentShape(.rect)
        .canLeaveToDo(event)
    }
}
