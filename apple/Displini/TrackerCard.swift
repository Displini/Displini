import DispliniKit
import SwiftData
import SwiftUI

/// Something from a tracker on the timeline. Tapping it marks it as done, or opens its tracker.
struct TrackerCard: View {
    @Environment(\.isCompactCard) private var isCompact
    let item: TrackerItem
    let day: DayKey
    let overlapsEarlier: Bool

    var body: some View {
        TrackerRow(item: item, day: day, overlapsEarlier: overlapsEarlier)
            .padding(.horizontal, isCompact ? 8 : 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct TrackerRow: View {
    @Environment(\.modelContext) private var context
    let item: TrackerItem
    let day: DayKey
    var overlapsEarlier = false
    @State private var opensFeature = false
    @State private var logsMeal = false
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.isCompactCard) private var isCompact
    @Environment(\.isSideBySide) private var isSideBySide

    private static let compactButton = 32.0

    private var isDone: Bool { item.isDone(on: day) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let line = isCompact
                ? AnyLayout(ZStackLayout(alignment: .topTrailing)) : AnyLayout(HStackLayout(alignment: .top, spacing: 4))
            line {
                Button {
                    if item.meal != nil {
                        logsMeal = true
                    } else if item.isCheckable {
                        toggle()
                    } else {
                        opensFeature = true
                    }
                } label: {
                    CardLine(isDone: item.isCheckable ? isDone : nil, buttonWidth: Self.compactButton) {
                        if !size.isAccessibilitySize {
                            EmojiBadge(emoji: item.emoji, color: Color(hex: item.colorHex), isDone: isDone)
                        }
                    } details: {
                        details
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressCard)
                // A meal that is logged still opens.
                .allowsHitTesting(!isTicked)
                .accessibilityLabel(label)
                .sheet(isPresented: $logsMeal) {
                    if let kind = item.meal { FoodLogView(kind: kind, day: day) }
                }
                .accessibilityValue([time, item.detail].filter { !$0.isEmpty }.joined(separator: ", "))

                Button { opensFeature = true } label: {
                    Image(systemName: "chevron.right")
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                        .frame(width: isCompact ? Self.compactButton : 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(height: CardLayout.badge)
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
                .padding(.leading, size.isAccessibilitySize || isCompact ? 0 : CardLayout.titleLeading)
            }
            if item.hasNote {
                WindDownNote(day: day, minute: item.start ?? 0)
                    .padding(.leading, size.isAccessibilitySize || isCompact ? 0 : CardLayout.titleLeading)
            }
        }
        .untickedByMark(isDone: isTicked, title: item.title, action: toggle)
        .padding(.vertical, 4)
        .sheet(isPresented: $opensFeature) { FeatureSheet(feature: item.feature) }
    }

    private var isTicked: Bool { isDone && item.meal == nil }

    private var label: Text {
        if item.meal != nil { return isDone ? Text("\(item.title), logged") : Text("Log \(item.title)") }
        guard item.isCheckable else { return Text(item.title) }
        return isDone ? Text("\(item.title), done") : Text("Mark \(item.title) as done")
    }

    private var time: String {
        guard let time = item.timelineItem else { return "" }
        return item.duration > 5
            ? "\(TimeText.clock(time.start)) – \(TimeText.clock(time.end))" : TimeText.clock(time.start)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.title)
                .font(.headline)
                // What was eaten isn't crossed out.
                .strikethrough(isDone && item.meal == nil)
                .foregroundStyle(isDone ? Color.muted : .primary)
                .fixedSize(horizontal: false, vertical: true)
            if !item.detail.isEmpty {
                Text(item.detail).font(.footnote).foregroundStyle(Color.muted)
            }
            if !time.isEmpty {
                Text(time)
                    .font(.caption)
                    .lineLimit(size.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(Color.muted)
            }
            // Next to each other, it can be seen.
            if overlapsEarlier, !isSideBySide {
                Label("Overlaps", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(Color.muted)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private func toggle() {
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.feedback) { item.setDone(!isDone, on: day) }
        context.saveNow()
    }
}

/// Something short during other things, such as medication at work. It is one line instead of a card.
struct TrackerMark: View {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.modelContext) private var context
    let item: TrackerItem
    let day: DayKey
    @State private var opensFeature = false

    private var isDone: Bool { item.isDone(on: day) }

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                // Without it, a name in large text has room for its words.
                if !size.isAccessibilitySize { Text(item.emoji).accessibilityHidden(true) }
                let line = size.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 8))
                line {
                    Text(item.title)
                        .fontWeight(.medium)
                        .strikethrough(isDone)
                        .foregroundStyle(isDone ? Color.muted : .primary)
                        .lineLimit(size.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                    if let start = item.start {
                        Text(TimeText.clock(start)).monospacedDigit().foregroundStyle(Color.muted).layoutPriority(1)
                    }
                }
                .padding(.vertical, size.isAccessibilitySize ? 8 : 0)
                Spacer(minLength: 0)
                CheckMark(isDone: isDone).anchorPreference(key: MarkBounds.self, value: .bounds) { $0 }
            }
            .font(.subheadline)
            .multilineTextAlignment(.leading)
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .frame(minHeight: 44)
            .cardBackground()
            .contentShape(.rect)
        }
        .buttonStyle(.pressCard)
        .allowsHitTesting(!isDone)
        .accessibilityLabel(isDone ? Text("\(item.title), done") : Text("Mark \(item.title) as done"))
        .accessibilityValue([item.start.map(TimeText.clock) ?? "", item.detail].filter { !$0.isEmpty }.joined(separator: ", "))
        .untickedByMark(isDone: isDone, title: item.title, action: toggle)
        .contentShape(.rect)
        .contextMenu {
            Button { opensFeature = true } label: {
                Label { Text("Open \(Text(item.feature.title))") } icon: { Image(systemName: "chevron.right") }
            }
        }
        .sheet(isPresented: $opensFeature) { FeatureSheet(feature: item.feature) }
    }

    private func toggle() {
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.feedback) { item.setDone(!isDone, on: day) }
        context.saveNow()
    }
}

/// Steps that can be ticked off on a card.
struct ChecklistView: View {
    let items: [ChecklistItem]
    let isChecked: (ChecklistItem) -> Bool
    let setChecked: (ChecklistItem, Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                let isOn = isChecked(item)
                Button {
                    Haptics.play(.selection)
                    withAnimation(.feedback) { setChecked(item, !isOn) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isOn ? "checkmark.circle" : "circle")
                            .foregroundStyle(isOn ? AnyShapeStyle(Color.brandText) : AnyShapeStyle(Color.muted))
                        Text(item.text)
                            .font(.subheadline)
                            .strikethrough(isOn)
                            .foregroundStyle(isOn ? Color.muted : .primary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressCard)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}
