import DispliniKit
import SwiftUI

struct TaskRow: View {
    let task: PlannerTask
    let overlapsEarlier: Bool
    let progress: Double
    let height: Double
    let onToggle: () -> Void
    let onOpen: () -> Void

    private var color: Color { Color(hex: task.colorHex) }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    badge
                    details
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the task")

            Button(action: onToggle) {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(task.isCompleted ? AnyShapeStyle(color) : AnyShapeStyle(.secondary))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: task.isCompleted) { _, done in done }
            .accessibilityLabel(task.isCompleted ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
        }
        .frame(minHeight: height)
        .padding(.vertical, 4)
    }

    /// Fills from the top as the task's time passes.
    private var badge: some View {
        Text(task.emoji)
            .font(.title2)
            .frame(width: 52)
            .frame(maxHeight: .infinity)
            .background {
                GeometryReader { space in
                    color.opacity(0.25)
                    color.opacity(0.75).frame(height: space.size.height * progress)
                }
            }
            .clipShape(Capsule())
            .accessibilityHidden(true)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let start = task.startMinute, let item = task.timelineItem {
                HStack(spacing: 6) {
                    Text("\(TimeText.clock(start)) – \(TimeText.clock(item.end))")
                    if task.alertMinutesBefore != nil {
                        Image(systemName: "bell.fill").accessibilityLabel("Alert on")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Text(task.title)
                .font(.headline)
                .strikethrough(task.isCompleted)
                .foregroundStyle(task.isCompleted ? .secondary : .primary)
            if !task.notes.isEmpty {
                Text(task.notes).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            if overlapsEarlier {
                Label("Overlaps another task", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

struct FreeTimeRow: View {
    let minutes: Int
    let progress: Double
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Capsule()
                .fill(progress >= 1 ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary))
                .frame(width: 4, height: 44)
                .frame(width: 52)
            Text("\(TimeText.duration(minutes)) free").font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            if progress < 1 {
                Button("Add Task", systemImage: "plus", action: onAdd)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Add a task in this free time")
            }
        }
        .padding(.vertical, 4)
    }
}
