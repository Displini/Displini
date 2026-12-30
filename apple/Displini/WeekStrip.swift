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

/// Stops with a day in the middle, and at most a week further than where the finger came down. It rolls on for a
/// shorter time than other lists do.
private struct FewDays: ScrollTargetBehavior {
    let dayWidth: Double
    /// Where the wheel is when the finger lets go.
    let current: Double

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard dayWidth > 0 else { return }
        let start = context.originalTarget.rect.minX
        let calmer = current + (target.rect.minX - current) * 0.4
        let limited = min(max(calmer, start - 7 * dayWidth), start + 7 * dayWidth)
        target.rect.origin.x = (limited / dayWidth).rounded() * dayWidth
    }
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

    private static let reach = 60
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
                if isNew {
                    position = ScrollPosition(x: Double(selection.ordinal - anchor.ordinal + Self.reach - Self.shown / 2) * new / Double(Self.shown))
                } else {
                    position.scrollTo(x: offset(of: selection.ordinal - anchor.ordinal))
                }
            }
            .onChange(of: selection) { turnToSelection() }
    }

    private var wheel: some View {
        ScrollView(.horizontal) {
            // Not lazy: that kept its old width when the row got its real size, and then showed the last days.
            HStack(spacing: 0) {
                ForEach(-Self.reach...Self.reach, id: \.self) { index in
                    day(at: index).frame(width: dayWidth)
                }
            }
            .scrollTargetLayout()
            .frame(width: dayWidth * Double(2 * Self.reach + 1), alignment: .leading)
        }
        // One flick passes a few days at most, and always stops with a day in the middle.
        .scrollTargetBehavior(FewDays(dayWidth: dayWidth, current: offset(of: middle)))
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .onScrollGeometryChange(for: Int.self) { middle(in: $0) } action: { _, new in
            middle = new
        }
        .onScrollPhaseChange { _, phase, context in
            // A quick flick can skip `interacting`. A turn by the app itself is `animating`.
            if phase == .interacting || phase == .decelerating { isTurnedByHand = true }
            guard phase == .idle, isTurnedByHand else { return }
            isTurnedByHand = false
            // Not `middle`, which can still be a step behind.
            selection = anchor.adding(days: middle(in: context.geometry))
        }
        // It opens at its anchor, which may not be the picked day when it comes back after a while.
        .onAppear {
            if selection != anchor { position.scrollTo(x: offset(of: selection.ordinal - anchor.ordinal)) }
        }
    }

    private func day(at index: Int) -> some View {
        let day = anchor.adding(days: index)
        // Only near the middle: working it out for every day makes a fast turn stutter.
        let progress = abs(index - middle) <= 10 ? progress(day) : DayProgress(done: 0, total: 0)
        return Button { selection = day } label: {
            label(for: day, isMiddle: index == middle, progress: progress)
                // Otherwise the old number fades out here when the wheel is built around another day.
                .id(day)
        }
            .buttonStyle(.press)
            .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
            .accessibilityValue(value(for: day, progress: progress))
            .accessibilityAddTraits(day == selection ? .isSelected : [])
            .accessibilityIdentifier("day")
            // VoiceOver would otherwise go through months of days to get to the tasks.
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
                // Always marks today, wherever the wheel is.
                .overlay(alignment: .bottom) {
                    if day == today { Circle().fill(Color.brand).frame(width: 5, height: 5).offset(y: 3) }
                }
                .frame(width: 40, height: 40)
                // Empty on a day without tasks. Without it, a new day looks as if its progress is missing.
                .background { ProgressRing(fraction: progress.fraction, width: 3) }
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
            withAnimation(reduceMotion ? nil : .turning) { position.scrollTo(x: offset(of: index)) }
        }
    }
}
