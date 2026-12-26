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
        .padding(.horizontal, 6)
        .padding(.vertical, 10)
    }

    private func label(for day: DayKey, trackers: TrackerData) -> some View {
        let isSelected = day == selection
        let dayTasks = tasks.filter { $0.occurs(on: day) }
        let items = trackers.items(on: day).filter(\.isCheckable)
        let done = dayTasks.filter { $0.isCompleted(on: day) }.count + items.filter { $0.isDone(on: day) }.count
        let total = dayTasks.count + items.count
        let progress = total == 0 ? 0 : Double(done) / Double(total)

        return VStack(spacing: 1) {
            Text(day.date().formatted(.dateTime.weekday(.abbreviated)))
                .font(.caption2)
                .foregroundStyle(isSelected ? AnyShapeStyle(Color("AccentText")) : AnyShapeStyle(.secondary))
            Text(day.day, format: .number)
                .font(isSelected ? .title3.bold() : .headline)
                .foregroundStyle(isSelected ? Color("AccentText") : Color.primary)
            if day.month == today.month {
                Circle().fill(day == today ? Color.accentColor : .clear).frame(width: 5, height: 5)
            } else {
                Text(day.date().formatted(.dateTime.month(.abbreviated)))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: 58)
        .overlay {
            Capsule().inset(by: 2).stroke(Color.accentColor.opacity(0.25), lineWidth: isSelected ? 3.5 : 2.5)
            Capsule().inset(by: 2).trim(from: 0, to: progress)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: isSelected ? 3.5 : 2.5, lineCap: .round))
        }
        .contentShape(Capsule())
    }

    private func arrow(_ title: LocalizedStringKey, image: String, days: Int) -> some View {
        Button {
            selection = selection.adding(days: days)
        } label: {
            Label(title, systemImage: image)
                .labelStyle(.iconOnly)
                .font(.footnote)
                .frame(width: 22, height: 58)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }
}
