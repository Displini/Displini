import DispliniKit
import SwiftData
import SwiftUI

/// Seven days with today in the middle, each with a ring that fills as its tasks are done.
struct WeekStrip: View {
    @Query(filter: #Predicate<PlannerTask> { $0.dayString != "" }) private var tasks: [PlannerTask]
    @Trackers() private var trackers
    @Binding var selection: DayKey
    let today: DayKey

    var body: some View {
        let trackers = trackers
        HStack(spacing: 4) {
            arrow("Previous week", image: "chevron.left", days: -7)
            ForEach(selection.week(centeredOn: today), id: \.self) { day in
                Button { selection = day } label: { label(for: day, trackers: trackers) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
                    .accessibilityAddTraits(day == selection ? .isSelected : [])
            }
            arrow("Next week", image: "chevron.right", days: 7)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 4)
        .padding(.vertical, 12)
    }

    private func label(for day: DayKey, trackers: TrackerData) -> some View {
        let isSelected = day == selection
        let dayTasks = tasks.filter { $0.occurs(on: day) }
        let items = trackers.items(on: day).filter(\.isCheckable)
        let done = dayTasks.filter { $0.isCompleted(on: day) }.count + items.filter { $0.isDone(on: day) }.count
        let total = dayTasks.count + items.count
        let progress = total == 0 ? 0 : Double(done) / Double(total)

        return VStack(spacing: 4) {
            Text(day.date().formatted(.dateTime.weekday(.abbreviated)))
                .font(.caption2.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .primary : Color.muted)
            Text(day.day, format: .number)
                .font(.body.weight(isSelected || day == today ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color("Page") : day == today ? Color.brandText : .primary)
                .frame(width: 40, height: 40)
                .background {
                    if isSelected { Circle().fill(.primary).padding(4) }
                    if total > 0 {
                        Circle().inset(by: 1.5).stroke(Color("Track"), lineWidth: 2.5)
                        Circle().inset(by: 1.5).trim(from: 0, to: progress)
                            .stroke(Color.brand, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                }
            if showsMonth {
                Text(day.month == today.month ? "" : day.date().formatted(.dateTime.month(.abbreviated)))
                    .font(.system(size: 9))
                    .foregroundStyle(Color.muted)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: progress)
        .contentShape(Rectangle())
    }

    /// Only when the week reaches into another month.
    private var showsMonth: Bool { selection.week(centeredOn: today).contains { $0.month != today.month } }

    private func arrow(_ title: LocalizedStringKey, image: String, days: Int) -> some View {
        Button {
            selection = selection.adding(days: days)
        } label: {
            Label(title, systemImage: image)
                .labelStyle(.iconOnly)
                .font(.footnote)
                .frame(width: 18, height: 64)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.muted)
    }
}
