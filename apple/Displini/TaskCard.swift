import DispliniKit
import SwiftData
import SwiftUI

/// A task on the timeline. Tapping it marks it as done, and the pencil opens it.
struct TaskCard: View {
    @Environment(\.modelContext) private var context
    let task: PlannerTask
    let day: DayKey
    let overlapsEarlier: Bool
    @Binding var editor: EditorRequest?
    @State private var confirmsDelete = false

    private var isDone: Bool { task.isCompleted(on: day) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Button(action: toggle) {
                    HStack(spacing: 12) {
                        EmojiBadge(emoji: task.emoji, color: Color(hex: task.colorHex), isDone: isDone)
                        details
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.success, trigger: isDone) { _, done in done }
                .accessibilityLabel(isDone ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")

                Button { editor = .edit(task, day: day) } label: {
                    Image(systemName: "pencil")
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit \(task.title)")
            }
            if !task.checklist.isEmpty { checklist }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardBackground()
        .contextMenu {
            Button("Edit", systemImage: "pencil") { editor = .edit(task, day: day) }
            Button("Delete", systemImage: "trash", role: .destructive) {
                if task.repeatRule == nil { context.remove(task) } else { confirmsDelete = true }
            }
        }
        .deleteDialog(for: task, on: day, isPresented: $confirmsDelete)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(task.title)
                .font(.headline)
                .strikethrough(isDone)
                .foregroundStyle(isDone ? .secondary : .primary)
            if !task.notes.isEmpty {
                Text(task.notes).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            }
            HStack(spacing: 6) {
                if task.isImportant {
                    Image(systemName: "flag.fill").foregroundStyle(.red).accessibilityLabel("Important")
                }
                if task.alertMinutesBefore != nil {
                    Image(systemName: "bell.fill").accessibilityLabel("Alert on")
                }
                if task.repeatRule != nil {
                    Image(systemName: "repeat").accessibilityLabel("Repeats")
                }
                if overlapsEarlier {
                    Label("Overlaps", systemImage: "exclamationmark.triangle")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
    }

    private var checklist: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(task.checklist) { item in
                let isChecked = task.isChecked(item, on: day)
                Button {
                    withAnimation(.snappy) { task.setChecked(!isChecked, item, on: day) }
                    context.saveNow()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isChecked ? "checkmark.circle" : "circle")
                            .foregroundStyle(isChecked ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
                        Text(item.text)
                            .font(.subheadline)
                            .strikethrough(isChecked)
                            .foregroundStyle(isChecked ? .secondary : .primary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isChecked ? .isSelected : [])
            }
        }
        .padding(.leading, 56)
    }

    private func toggle() {
        withAnimation(.snappy) { task.setCompleted(!isDone, on: day) }
        context.saveNow()
    }
}

/// A calendar event on the timeline.
struct EventCard: View {
    let event: CalendarEntry

    var body: some View {
        EventRow(event: event)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .cardBackground()
    }
}

extension View {
    func cardBackground() -> some View {
        background(Color("Card"), in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)) }
            .shadow(color: .black.opacity(0.04), radius: 3, y: 1)
    }
}
