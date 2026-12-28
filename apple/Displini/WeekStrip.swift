import DispliniKit
import SwiftData
import SwiftUI

/// Seven days with the selected one in the middle, each with a ring that fills as its tasks are done.
struct WeekStrip: View {
    @Query(filter: #Predicate<PlannerTask> { $0.dayString != "" }) private var tasks: [PlannerTask]
    @Trackers() private var trackers
    @Binding var selection: DayKey
    let today: DayKey

    var body: some View {
        let trackers = trackers, tasks = TaskIndex(tasks)
        HStack(spacing: 2) {
            arrow("Previous week", image: "chevron.left", days: -7)
            ForEach(selection.week(centeredOn: selection), id: \.self) { day in
                let progress = progress(on: day, tasks: tasks, trackers: trackers)
                Button { selection = day } label: { label(for: day, progress: progress) }
                    .buttonStyle(.press)
                    .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
                    .accessibilityValue(progress.total == 0 ? "" : "\(progress.done) of \(progress.total) tasks completed")
                    .accessibilityAddTraits(day == selection ? .isSelected : [])
                    // Otherwise the tapped day moves with its press effect, and slides over the day next to it.
                    .geometryGroup()
                    // A day that leaves is gone at once, and a new one waits until the others have made room.
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.15).delay(0.15)), removal: .identity
                    ))
            }
            arrow("Next week", image: "chevron.right", days: 7)
        }
        // The picked day slides to the middle.
        .animation(.move, value: selection)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 4)
        .padding(.vertical, 12)
    }

    private func progress(on day: DayKey, tasks: TaskIndex, trackers: TrackerData) -> (done: Int, total: Int) {
        let dayTasks = tasks.on(day)
        let items = trackers.items(on: day).filter(\.isCheckable)
        let done = dayTasks.filter { $0.isCompleted(on: day) }.count + items.filter { $0.isDone(on: day) }.count
        return (done, dayTasks.count + items.count)
    }

    private func label(for day: DayKey, progress: (done: Int, total: Int)) -> some View {
        let isSelected = day == selection
        let fraction = progress.total == 0 ? 0 : Double(progress.done) / Double(progress.total)
        return VStack(spacing: 4) {
            Text(day.date().formatted(.dateTime.weekday(.abbreviated)))
                .font(.caption2.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .primary : Color.muted)
            Text(day.day, format: .number)
                .font(isSelected ? .title3.weight(.bold) : .body.weight(day == today ? .semibold : .regular))
                .foregroundStyle(isSelected ? .primary : day == today ? Color.brandText : Color.muted)
                .frame(width: 40, height: 40)
                // Empty on a day without tasks. Without it, a new day looks as if its progress is missing.
                .background { ProgressRing(fraction: fraction, width: 3) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .animation(.filling, value: fraction)
        .contentShape(Rectangle())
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
