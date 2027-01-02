import DispliniKit
import SwiftData
import SwiftUI

/// Something from a tracker on the timeline. Tapping it marks it as done, or opens its tracker.
struct TrackerCard: View {
    @Environment(\.isCompactCard) private var isCompact
    let item: TrackerItem
    let day: DayKey
    let overlapsEarlier: Bool
    /// Set only while it is going on.
    let minutesLeft: Int?

    private var isNow: Bool { minutesLeft != nil && !item.isMoment && !item.isDone(on: day) }

    var body: some View {
        TrackerRow(item: item, day: day, overlapsEarlier: overlapsEarlier, minutesLeft: item.isMoment ? nil : minutesLeft)
            .padding(.horizontal, isCompact ? 8 : 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .flowBackground(isOn: isNow)
            .contentShape(.rect)
            .swipesToOpen(item)
    }
}

struct TrackerRow: View {
    @Environment(\.modelContext) private var context
    let item: TrackerItem
    let day: DayKey
    var overlapsEarlier = false
    /// Set when it stands on the flowing colour.
    var minutesLeft: Int?
    @State private var opensFeature = false
    @State private var logsMeal = false
    @State private var asksToTakeBack = false
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.isCompactCard) private var isCompact
    @Environment(\.isSideBySide) private var isSideBySide
    @Environment(\.isInScrollingRow) private var isInScrollingRow
    @Environment(\.cardPiece) private var piece

    private static let compactButton = 32.0

    private var isDone: Bool { item.isDone(on: day) }

    /// Elsewhere it is behind a swipe to the left, like on a task.
    private var showsPencil: Bool {
        #if os(macOS)
        true
        #else
        isInScrollingRow
        #endif
    }

    private var writesHere: Bool { item.hasNote && piece?.isFirst != false }

    private var logsHere: Bool { item.meal != nil && !isDone }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let line = isCompact
                ? AnyLayout(ZStackLayout(alignment: .topTrailing)) : AnyLayout(HStackLayout(alignment: .top, spacing: 4))
            line {
                Button {
                    if item.opensLog {
                        logsMeal = true
                    } else if isTakenDose {
                        asksToTakeBack = true
                    } else if item.isCheckable {
                        toggle()
                    } else {
                        opensFeature = true
                    }
                } label: {
                    CardLine(
                        isDone: item.isCheckable ? isDone : nil,
                        buttonWidth: logsHere || writesHere || showsPencil ? Self.compactButton : 0
                    ) {
                        if !size.isAccessibilitySize {
                            EmojiBadge(emoji: item.emoji, color: Color(hex: item.colorHex), isDone: isDone)
                        }
                    } details: {
                        details
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressCard)
                .accessibilityLabel(label)
                .sheet(isPresented: $logsMeal) {
                    if let kind = item.meal { FoodLogView(kind: kind, day: day).leavesCard() }
                }
                .accessibilityValue([time, item.detail].filter { !$0.isEmpty }.joined(separator: ", "))
                .accessibilityAction(named: "Edit") { opensFeature = true }

                if logsHere, let kind = item.meal {
                    LogButton(isSmall: isCompact) { logsMeal = true }
                        .accessibilityLabel(Text("Log \(kind.name)"))
                        // The whole card of a meal does the same.
                        .accessibilityHidden(item.opensLog)
                        .frame(height: CardLayout.badge)
                } else if writesHere {
                    WindDownButton(day: day, minute: item.start ?? 0, isSmall: isCompact)
                        .frame(height: CardLayout.badge)
                }
                if showsPencil, !logsHere, !(writesHere && isCompact) {
                    Button { opensFeature = true } label: {
                        Image(systemName: "pencil")
                            .foregroundStyle(.lessImportant)
                            .frame(width: isCompact ? Self.compactButton : 36, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(height: CardLayout.badge)
                    .accessibilityLabel("Edit \(item.title)")
                    .help("Edit")
                }
            }
            if piece?.isFirst != false, let owner = item.checklistOwner, !item.checklist.isEmpty {
                ChecklistView(
                    items: item.checklist,
                    isChecked: { owner.isChecked($0, on: day) },
                    setChecked: { step, checked in
                        let areStepsDone = { item.checklist.allSatisfy { owner.isChecked($0, on: day) } }
                        let wasDone = areStepsDone()
                        owner.setChecked(checked, step, on: day)
                        if item.endsWithItsSteps, let done = ChecklistItem.completion(
                            wasDone: wasDone, isDone: areStepsDone(), isCompleted: item.isDone(on: day)
                        ) {
                            if done { Haptics.play(.success) }
                            item.setDone(done, on: day)
                        }
                        context.saveNow()
                    }
                )
                .padding(.leading, size.isAccessibilitySize || isCompact ? 0 : CardLayout.titleLeading)
            }
            if writesHere {
                WindDownNote(day: day)
                    .padding(.leading, size.isAccessibilitySize || isCompact ? 0 : CardLayout.titleLeading)
            }
            // Ticked off, it keeps the room, so what is below doesn't jump up.
            if let minutesLeft, let time = item.timelineItem {
                Spacer(minLength: 0)
                ElapsedLine(minutesLeft: minutesLeft, from: piece?.start ?? time.start, to: piece?.end ?? time.end)
                    .opacity(isDone ? 0 : 1)
                    .padding(.bottom, 4)
            }
        }
        .tickedByIcon(isOn: isTakenDose, isDone: true, title: item.title, action: toggle)
        .confirmationDialog(
            "Mark \(item.title) as not taken?", isPresented: $asksToTakeBack, titleVisibility: .visible
        ) {
            Button("Not Taken", action: toggle)
        }
        .padding(.vertical, 4)
        .sheet(isPresented: $opensFeature) { FeatureSheet(feature: item.feature).leavesCard() }
    }

    private var isTakenDose: Bool { isDone && item.isMoment }

    private var label: Text {
        if item.opensLog { return isDone ? Text("\(item.title), logged") : Text("Log \(item.title)") }
        guard item.isCheckable else { return Text(item.title) }
        if isTakenDose { return Text("\(item.title), done") }
        return isDone ? Text("Mark \(item.title) as not done") : Text("Mark \(item.title) as done")
    }

    private var time: String {
        if let piece { return piece.text }
        guard let time = item.timelineItem else { return "" }
        return item.duration > 5
            ? "\(TimeText.clock(time.start)) – \(TimeText.clock(time.end))" : TimeText.clock(time.start)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.title)
                .font(.headline)
                .strikethrough(isDone)
                .foregroundStyle(isDone ? AnyShapeStyle(.lessImportant) : AnyShapeStyle(.primary))
                .fixedSize(horizontal: false, vertical: true)
            if !item.detail.isEmpty {
                Text(item.detail).font(.footnote).foregroundStyle(.lessImportant)
            }
            if !time.isEmpty {
                CardTime(time: time, minutesLeft: isCompact || isDone ? nil : minutesLeft)
                    .font(.caption)
                    .foregroundStyle(.lessImportant)
            }
            // Next to each other, it can be seen.
            if overlapsEarlier, !isSideBySide {
                Label("Overlaps", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.lessImportant)
            }
        }
        .multilineTextAlignment(.leading)
        // Without a time, a title alone stands in the middle of its icon, like a task for the whole day.
        .frame(minHeight: time.isEmpty ? CardLayout.badge : nil)
    }

    private func toggle() {
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.feedback) { item.setDone(!isDone, on: day) }
        context.saveNow()
    }
}

/// A small button at the right of a card. At first it opens the food log.
struct LogButton: View {
    var title: LocalizedStringKey = "Log"
    var symbol = "plus"
    /// Only the plus, where there is no room for the word.
    var isSmall = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.play(.tap)
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol).imageScale(.small)
                if !isSmall { Text(title) }
            }
            .font(.subheadline.weight(.semibold))
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .fixedSize()
            .padding(.horizontal, isSmall ? 0 : 12)
            .frame(minWidth: 32, minHeight: 32)
            .modifier(LogSurface())
            // Easy to hit, although it looks lower.
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.press)
    }
}

private struct LogSurface: ViewModifier {
    @Environment(\.isOnFlow) private var isOnFlow
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.background(isOnFlow ? .white.opacity(colorScheme == .dark ? 0.18 : 0.5) : Color("Tile"), in: .capsule)
    }
}

/// Steps that can be ticked off on a card.
struct ChecklistView: View {
    @Environment(\.isOnFlow) private var isOnFlow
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
                            .foregroundStyle(isOn && !isOnFlow ? AnyShapeStyle(Color.brandText) : AnyShapeStyle(.lessImportant))
                        Text(item.text)
                            .font(.subheadline)
                            .strikethrough(isOn)
                            .foregroundStyle(isOn ? AnyShapeStyle(.lessImportant) : AnyShapeStyle(.primary))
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
