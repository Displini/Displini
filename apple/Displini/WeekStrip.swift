import DispliniKit
import SwiftUI

struct WeekStrip: View {
    @Binding var selection: DayKey
    let today: DayKey

    var body: some View {
        HStack(spacing: 4) {
            arrow("Previous week", image: "chevron.left", days: -7)
            ForEach(selection.week(), id: \.self) { day in
                Button { selection = day } label: { label(for: day) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
                    .accessibilityAddTraits(day == selection ? .isSelected : [])
            }
            arrow("Next week", image: "chevron.right", days: 7)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
    }

    private func label(for day: DayKey) -> some View {
        VStack(spacing: 2) {
            Text(day.date().formatted(.dateTime.weekday(.abbreviated)))
                .font(.caption2)
                .foregroundStyle(day == selection ? Color.black : Color.secondary)
            Text(day.day, format: .number)
                .font(.headline)
                .foregroundStyle(day == selection ? Color.black : Color.primary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background {
            Capsule().fill(day == selection ? Color.accentColor : .clear)
            Capsule().strokeBorder(day == today ? Color.accentColor : .clear, lineWidth: 2)
        }
        .contentShape(Capsule())
    }

    private func arrow(_ title: LocalizedStringKey, image: String, days: Int) -> some View {
        Button {
            selection = selection.adding(days: days)
        } label: {
            Label(title, systemImage: image)
                .labelStyle(.iconOnly)
                .frame(width: 28, height: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }
}
