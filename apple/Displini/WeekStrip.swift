import DispliniKit
import SwiftData
import SwiftUI

/// Seven days with today in the middle, each with a line that fills as its tasks are done.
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

        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(spacing: 1) {
            Text(day.date().formatted(.dateTime.weekday(.abbreviated)))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isSelected ? AnyShapeStyle(.black.opacity(0.7)) : AnyShapeStyle(.secondary))
            Text(day.day, format: .number)
                .font(.title3.weight(.heavy))
                .foregroundStyle(isSelected ? .black : day == today ? Color.brandText : .primary)
            if day.month == today.month {
                Capsule()
                    .fill(isSelected ? AnyShapeStyle(.black.opacity(0.2)) : AnyShapeStyle(Color("Track")))
                    .frame(width: 20, height: 4)
                    .overlay(alignment: .leading) {
                        Capsule().fill(isSelected ? .black : Color.brand).frame(width: 20 * progress, height: 4)
                    }
                    .padding(.vertical, 3)
            } else {
                Text(day.date().formatted(.dateTime.month(.abbreviated)))
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.black.opacity(0.7)) : AnyShapeStyle(.secondary))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background {
            if isSelected {
                shape.fill(Color.brandGradient).shadow(color: .brand.opacity(0.4), radius: 8, y: 4)
            } else {
                shape.fill(Color("Card").opacity(0.7))
                shape.strokeBorder(day == today ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.primary.opacity(0.06)))
            }
        }
        .animation(.snappy, value: isSelected)
        .contentShape(shape)
    }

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
        .foregroundStyle(.secondary)
    }
}
