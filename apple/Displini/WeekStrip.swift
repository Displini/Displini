import DispliniKit
import SwiftData
import SwiftUI

/// A row of days that turns like a wheel, with the selected one in the middle.
/// Each has a ring that fills as its tasks are done.
struct WeekStrip: View {
    @Query(filter: #Predicate<PlannerTask> { $0.dayString != "" }) private var tasks: [PlannerTask]
    @Trackers() private var trackers
    @Binding var selection: DayKey
    let today: DayKey

    var body: some View {
        let trackers = trackers, tasks = TaskIndex(tasks)
        HStack(spacing: 2) {
            arrow("Previous week", image: "chevron.left", days: -7)
            DayWheel(selection: $selection, today: today) { progress(on: $0, tasks: tasks, trackers: trackers) }
            arrow("Next week", image: "chevron.right", days: 7)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 4)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private func progress(on day: DayKey, tasks: TaskIndex, trackers: TrackerData) -> DayProgress {
        let dayTasks = tasks.on(day)
        let items = trackers.items(on: day).filter(\.isCheckable)
        let done = dayTasks.filter { $0.isCompleted(on: day) }.count + items.filter { $0.isDone(on: day) }.count
        return DayProgress(done: done, total: dayTasks.count + items.count)
    }

    private func arrow(_ title: LocalizedStringKey, image: String, days: Int) -> some View {
        Button {
            selection = selection.adding(days: days)
        } label: {
            Label(title, systemImage: image)
                .labelStyle(.iconOnly)
                .font(.footnote)
                .frame(width: 28, height: 64)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .foregroundStyle(Color.muted)
    }
}

private struct DayProgress {
    let done: Int
    let total: Int

    var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }
}

/// Changes for as long as the wheel turns.
private struct Resting: Equatable {
    let middle: Int
    let isStill: Bool
    let picked: DayKey
}

/// The days themselves. Separate from the strip, so that turning it doesn't go through all tasks again.
private struct DayWheel: View {
    @Binding var selection: DayKey
    let today: DayKey
    let progress: (DayKey) -> DayProgress
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The day the wheel is built around. It has `reach` days on both sides.
    @State private var anchor: DayKey
    /// The day in the middle, counted from `anchor`. Follows the wheel while it turns.
    @State private var middle = 0
    @State private var position = ScrollPosition()
    @State private var width = 0.0
    @State private var isTurnedByHand = false
    @State private var isStill = true

    private static let reach = 400
    private static let shown = 7

    init(selection: Binding<DayKey>, today: DayKey, progress: @escaping (DayKey) -> DayProgress) {
        _selection = selection
        self.today = today
        self.progress = progress
        _anchor = State(initialValue: selection.wrappedValue)
    }

    private var dayWidth: Double { width / Double(Self.shown) }

    var body: some View {
        // Gives the wheel its height, because a lazy stack would take all there is.
        label(for: selection, isMiddle: true, progress: DayProgress(done: 0, total: 0))
            .hidden()
            .accessibilityHidden(true)
            .overlay { if width > 0 { wheel } }
            .onGeometryChange(for: Double.self) { $0.size.width } action: { new in
                let isNew = width == 0
                width = new
                // A new wheel starts in the middle by itself. Turning it there as well can bring it to the far end.
                if !isNew { position.scrollTo(x: offset(of: selection.ordinal - anchor.ordinal)) }
            }
            .onChange(of: selection) { turnToSelection() }
    }

    private var wheel: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(-Self.reach...Self.reach, id: \.self) { index in
                    day(at: index).frame(width: dayWidth)
                }
            }
            .scrollTargetLayout()
        }
        // One flick can pass many days, and always stops with a day in the middle.
        .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(.center, for: .initialOffset)
        .scrollPosition($position)
        .onScrollGeometryChange(for: Int.self) { middle(in: $0) } action: { _, new in
            middle = new
        }
        .onScrollPhaseChange { _, phase, context in
            // A quick flick can skip `interacting`. A turn by the app itself is `animating`.
            if phase == .interacting || phase == .decelerating { isTurnedByHand = true }
            isStill = phase == .idle
            guard phase == .idle, isTurnedByHand else { return }
            isTurnedByHand = false
            // Not `middle`, which can still be a step behind.
            selection = anchor.adding(days: middle(in: context.geometry))
        }
        // The row must never rest on other days than the page shows.
        .task(id: Resting(middle: middle, isStill: isStill, picked: selection)) {
            try? await Task.sleep(for: .seconds(0.5))
            let index = selection.ordinal - anchor.ordinal
            guard !Task.isCancelled, isStill, !isTurnedByHand, middle != index else { return }
            // Slightly beside it, because asking for the same place twice may do nothing.
            position.scrollTo(x: offset(of: index) + 0.5)
        }
        // It opens at its anchor, which may not be the picked day when it comes back after a while.
        .onAppear {
            if selection != anchor { position.scrollTo(x: offset(of: selection.ordinal - anchor.ordinal)) }
        }
    }

    private func day(at index: Int) -> some View {
        let day = anchor.adding(days: index)
        let progress = progress(day)
        return Button { selection = day } label: { label(for: day, isMiddle: index == middle, progress: progress) }
            .buttonStyle(.press)
            .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
            .accessibilityValue(value(for: day, progress: progress))
            .accessibilityAddTraits(day == selection ? .isSelected : [])
            .accessibilityIdentifier("day")
            // VoiceOver would otherwise go through a year of days to get to the tasks.
            .accessibilityHidden(abs(index - middle) > Self.shown / 2)
    }

    private func value(for day: DayKey, progress: DayProgress) -> Text {
        let tasks = progress.total == 0
            ? Text(verbatim: "") : Text("\(progress.done) of \(progress.total) tasks completed")
        guard day == today else { return tasks }
        return progress.total == 0 ? Text("Today") : Text("Today, \(tasks)")
    }

    private func label(for day: DayKey, isMiddle: Bool, progress: DayProgress) -> some View {
        VStack(spacing: 4) {
            Text(day.date().formatted(.dateTime.weekday(.abbreviated)))
                .font(.caption2.weight(isMiddle ? .semibold : .regular))
                .foregroundStyle(isMiddle ? .primary : Color.muted)
            Text(day.day, format: .number)
                .font(isMiddle ? .title3.weight(.bold) : .body.weight(day == today ? .semibold : .regular))
                .foregroundStyle(isMiddle ? .primary : day == today ? Color.brandText : Color.muted)
                .frame(width: 40, height: 40)
                // Empty on a day without tasks. Without it, a new day looks as if its progress is missing.
                .background { ProgressRing(fraction: progress.fraction, width: 3) }
            // Always marks today, wherever the wheel is.
            Circle().fill(day == today ? Color.brand : .clear).frame(width: 6, height: 6)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .animation(.feedback, value: isMiddle)
        .animation(.filling, value: progress.fraction)
        .contentShape(Rectangle())
    }

    private func middle(in geometry: ScrollGeometry) -> Int {
        Int((geometry.contentOffset.x / dayWidth).rounded()) + Self.shown / 2 - Self.reach
    }

    /// Where the wheel stands with this day in the middle.
    private func offset(of index: Int) -> Double { Double(index + Self.reach - Self.shown / 2) * dayWidth }

    private func turnToSelection() {
        let index = selection.ordinal - anchor.ordinal
        if abs(index - middle) > 31 || abs(index) > Self.reach - 31 {
            // Too far to turn to. The wheel is built again around the new day.
            anchor = selection
            middle = 0
            position.scrollTo(x: offset(of: 0))
        } else if index != middle {
            withAnimation(reduceMotion ? nil : .move) { position.scrollTo(x: offset(of: index)) }
        }
    }
}
