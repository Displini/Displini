import DispliniKit
import SwiftData
import SwiftUI

/// Something from a tracker on the timeline. Tapping it marks it as done, or opens its tracker.
struct TrackerCard: View {
    let item: TrackerItem
    let day: DayKey
    let overlapsEarlier: Bool

    var body: some View {
        TrackerRow(item: item, day: day, overlapsEarlier: overlapsEarlier)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .cardBackground()
    }
}

struct TrackerRow: View {
    @Environment(\.modelContext) private var context
    let item: TrackerItem
    let day: DayKey
    var overlapsEarlier = false
    @State private var opensFeature = false

    private var isDone: Bool { item.isDone(on: day) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Button {
                    if item.isCheckable { toggle() } else { opensFeature = true }
                } label: {
                    HStack(spacing: 12) {
                        EmojiBadge(emoji: item.emoji, color: Color(hex: item.colorHex), isDone: isDone)
                        details
                        Spacer(minLength: 0)
                        if item.isCheckable {
                            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(isDone ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.secondary))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label)

                Button { opensFeature = true } label: {
                    Image(systemName: "chevron.right")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Open \(Text(item.feature.title))"))
            }
            if let owner = item.checklistOwner, !item.checklist.isEmpty {
                ChecklistView(
                    items: item.checklist,
                    isChecked: { owner.isChecked($0, on: day) },
                    setChecked: { step, checked in
                        owner.setChecked(checked, step, on: day)
                        context.saveNow()
                    }
                )
                .padding(.leading, 56)
            }
        }
        .padding(.vertical, 4)
        .sheet(isPresented: $opensFeature) { FeatureSheet(feature: item.feature) }
    }

    private var label: Text {
        guard item.isCheckable else { return Text(item.title) }
        return isDone ? Text("Mark \(item.title) as not done") : Text("Mark \(item.title) as done")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.title)
                .font(.headline)
                .strikethrough(isDone)
                .foregroundStyle(isDone ? .secondary : .primary)
            if !item.detail.isEmpty {
                Text(item.detail).font(.footnote).foregroundStyle(.secondary)
            }
            if let time = item.timelineItem {
                Text(item.duration > 5 ? "\(TimeText.clock(time.start)) – \(TimeText.clock(time.end))" : TimeText.clock(time.start))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if overlapsEarlier {
                Label("Overlaps", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private func toggle() {
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.snappy) { item.setDone(!isDone, on: day) }
        context.saveNow()
    }
}

/// Steps that can be ticked off on a card.
struct ChecklistView: View {
    let items: [ChecklistItem]
    let isChecked: (ChecklistItem) -> Bool
    let setChecked: (ChecklistItem, Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(items) { item in
                let isOn = isChecked(item)
                Button {
                    Haptics.play(.selection)
                    withAnimation(.snappy) { setChecked(item, !isOn) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isOn ? "checkmark.circle" : "circle")
                            .foregroundStyle(isOn ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.secondary))
                        Text(item.text)
                            .font(.subheadline)
                            .strikethrough(isOn)
                            .foregroundStyle(isOn ? .secondary : .primary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}
